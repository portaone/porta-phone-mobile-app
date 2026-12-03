package com.webtrit.callkeep.services.services.incoming_call

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.annotation.Keep
import androidx.core.content.ContextCompat
import com.webtrit.callkeep.PCallkeepConnectionState
import com.webtrit.callkeep.PDelegateBackgroundRegisterFlutterApi
import com.webtrit.callkeep.PDelegateBackgroundServiceFlutterApi
import com.webtrit.callkeep.R
import com.webtrit.callkeep.common.AssetCacheManager
import com.webtrit.callkeep.common.CallDataConst
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.common.Log
import com.webtrit.callkeep.common.PendingBroadcastQueue
import com.webtrit.callkeep.common.PermissionsHelper
import com.webtrit.callkeep.common.StorageDelegate
import com.webtrit.callkeep.common.registerReceiverCompat
import com.webtrit.callkeep.common.sendInternalBroadcast
import com.webtrit.callkeep.managers.NotificationChannelManager
import com.webtrit.callkeep.models.CallEndedBy
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.models.NotificationAction
import com.webtrit.callkeep.models.toPCallkeepIncomingCallData
import com.webtrit.callkeep.notifications.IncomingCallNotificationBuilder
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.broadcaster.ConnectionEvent
import com.webtrit.callkeep.services.core.CallkeepCore
import com.webtrit.callkeep.services.core.ConnectionEventListener
import com.webtrit.callkeep.services.services.incoming_call.handlers.CallLifecycleHandler
import com.webtrit.callkeep.services.services.incoming_call.handlers.FlutterIsolateHandler
import com.webtrit.callkeep.services.services.incoming_call.handlers.IncomingCallHandler

@Keep
class IncomingCallService :
    Service(),
    ConnectionEventListener {
    private val incomingCallNotificationBuilder by lazy { IncomingCallNotificationBuilder() }

    // Held while an incoming call is ringing. Wakes the screen on devices where
    // full-screen intent is restricted (e.g. MIUI/HyperOS with USE_FULL_SCREEN_INTENT
    // denied). Released in onDestroy() or when the call is answered/declined.
    private var screenWakeLock: PowerManager.WakeLock? = null

    // Set to true only after IC_INITIALIZE is handled. Guards against a duplicate IC_INITIALIZE
    // arriving while the service is still processing a call (e.g. a second push while the first
    // call is still in the teardown window).
    private var isInitialized = false

    // A call whose IC_INITIALIZE arrived while this instance still had another call: the next
    // call the core put through once the first stopped ringing, or one beside an answered call.
    // It is shown by a fresh instance when this one is destroyed, if it still rings then.
    private var deferredLaunch: CallMetadata? = null

    // Set to true once syncPushIsolate has been dispatched. Prevents double-sync when both
    // the onStart() path (warm engine) and the establishFlutterCommunication() path (cold-start
    // deferred) would otherwise both deliver call data to the Dart isolate.
    private var callDataSynced = false

    // Set to true once the ringing phase of the shown call is over: a release arrived, or the
    // session finished. Guards against a second pass over the same call: a release can reach it
    // from releaseReceiver and from the early release taken at launch.
    private var isReleased = false

    // Set to true once the service has started stopping. The session's callback future is what
    // stops it; the residual budget and the independent timeout are the safety nets.
    private var isStopping = false

    // Set to true once the call has been answered and the notification has been stripped of its
    // buttons. The answer is observable from two places — the notification action and the
    // AnswerCall connection event — and either may arrive first, so the transition is done once
    // and every later observation is a no-op.
    private var areAnswerActionsDropped = false

    // Set to true once this service has given its notification up to the active-call one.
    // Guards against a repeat when ActiveCallService is restarted or re-delivered its intent.
    private var hasYieldedNotification = false

    // Releases that arrived before IC_INITIALIZE told this service which call it shows, with the
    // reason each was sent for. Held by this instance only: once the call is known, the entry for
    // it is taken and every other one is dropped, so a release for an unrelated call cannot
    // outlive this service and end a later call that reuses its id (a transfer back).
    private val earlyReleases = mutableMapOf<String, IncomingCallRelease>()

    // Receives IC_RELEASE_HANDED_OVER / IC_RELEASE_ENDED from release(), each naming its call;
    // see onReleaseRequested for why a release for another call is ignored.
    // Registered in onCreate() and unregistered in onDestroy() so it only lives while the
    // service is alive. If the service is not running the broadcast goes nowhere — no zombie
    // restart, no placeholder notification appearing after the call ends.
    private val releaseReceiver =
        object : BroadcastReceiver() {
            override fun onReceive(
                context: Context?,
                intent: Intent?,
            ) {
                val action = intent?.action ?: return
                if (action == IC_ACTIVE_CALL_VISIBLE) {
                    yieldNotificationToActiveCall()
                    return
                }
                val reason = IncomingCallRelease.entries.firstOrNull { it.name == action } ?: return
                val callId = intent.getStringExtra(CallDataConst.CALL_ID)
                if (callId == null) {
                    Log.e(TAG, "release $reason without a callId ignored")
                    return
                }
                onReleaseRequested(callId, reason, releaseEndedBy(intent.extras))
            }
        }

    private val timeoutHandler = Handler(Looper.getMainLooper())
    private val stopTimeoutRunnable =
        Runnable {
            Log.w(TAG, "Session finish timeout ($SESSION_FINISH_TIMEOUT_MS ms) reached. Stopping forcefully.")
            isStopping = true
            stopSelf()
        }

    private val independentTimeoutRunnable =
        Runnable {
            Log.w(TAG, "Independent service timeout ($INDEPENDENT_SERVICE_TIMEOUT_MS ms) reached. Stopping forcefully.")
            isStopping = true
            stopSelf()
        }

    private lateinit var incomingCallHandler: IncomingCallHandler
    private lateinit var isolateHandler: FlutterIsolateHandler
    private lateinit var callLifecycleHandler: CallLifecycleHandler

    fun getCallLifecycleHandler(): CallLifecycleHandler = callLifecycleHandler

    /** The call this service shows, or null until IC_INITIALIZE has named it. */
    private val shownCallId: String?
        get() = callLifecycleHandler.currentCallData?.callId

    /**
     * True when this service already shows a call other than [callId].
     *
     * The service shows exactly one call, but the release broadcast and the AnswerCall event are
     * sent for every call, so each is checked against the call on screen. Before IC_INITIALIZE
     * no call is shown and nothing counts as another call.
     */
    private fun showsAnotherCall(callId: String): Boolean = shownCallId.let { it != null && it != callId }

    override fun onConnectionEvent(
        event: ConnectionEvent,
        data: Bundle?,
    ) {
        // Only AnswerCall. Decline and hang-up reach this service as IC_RELEASE_ENDED; handling
        // them here too would run performEndCall twice and race the WebSocket teardown against
        // the SIP BYE.
        if (event != CallLifecycleEvent.AnswerCall) return
        val metadata = data?.let(CallMetadata::fromBundleOrNull) ?: return
        // An answer for another call, such as a replay of an active call's state, says nothing
        // about the call ringing here.
        if (showsAnotherCall(metadata.callId)) {
            Log.i(TAG, "AnswerCall for ${metadata.callId} ignored: this service shows $shownCallId")
            return
        }
        // Covers answers that never touch our notification: the system call UI, a Bluetooth
        // headset, a watch, Android Auto.
        dropAnswerActions()
        callLifecycleHandler.performAnswerCall(metadata)
    }

    override fun onCreate() {
        super.onCreate()
        setRunning(true)
        ContextHolder.init(applicationContext)
        AssetCacheManager.init(applicationContext)
        Log.initFromContext(applicationContext)
        // The incoming-call notification needs its channel before startForeground; after an
        // update a watch's channel exists only once something registers it, and a push can
        // start this service before the app is opened.
        NotificationChannelManager.registerNotificationChannels(applicationContext)

        Log.d(TAG, "IncomingCallService created")

        registerReceiverCompat(
            releaseReceiver,
            IntentFilter().apply {
                addAction(IncomingCallRelease.IC_RELEASE_ENDED.name)
                addAction(IncomingCallRelease.IC_RELEASE_HANDED_OVER.name)
                addAction(IC_ACTIVE_CALL_VISIBLE)
            },
            exported = false,
            permission = releaseBroadcastPermission(this),
        )

        CallkeepCore.instance.addConnectionEventListener(this)

        isolateHandler =
            FlutterIsolateHandler(this@IncomingCallService, this@IncomingCallService) {
                Log.d(TAG, "onStart: flutterApi=${callLifecycleHandler.flutterApi != null}, callDataSynced=$callDataSynced, callData=${callLifecycleHandler.currentCallData?.callId}")
                if (callDataSynced) {
                    Log.d(TAG, "onStart: callDataSynced already set — skipping duplicate syncPushIsolate")
                } else {
                    val data = callLifecycleHandler.currentCallData
                    callLifecycleHandler.flutterApi?.syncPushIsolate(
                        data,
                        onSuccess = {
                            callDataSynced = true
                            Log.d(TAG, "syncPushIsolate: success")
                            onSessionFinished(data?.callId)
                        },
                        onFailure = { e -> Log.e(TAG, "syncPushIsolate: failed: $e") },
                    ) ?: Log.w(TAG, "syncPushIsolate: flutterApi is null — will retry from establishFlutterCommunication")
                }
            }

        incomingCallHandler =
            IncomingCallHandler(
                service = this,
                notificationBuilder = incomingCallNotificationBuilder,
                isolateInitializer = isolateHandler,
            )

        callLifecycleHandler =
            CallLifecycleHandler(
                connectionController = DefaultCallConnectionController(),
                stopService = { stopSelf() },
                isolateHandler = isolateHandler,
            )
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        val metadata = intent?.extras?.let(CallMetadata::fromBundleOrNull)
        val action = intent?.action

        Log.d(TAG, "onStartCommand: $action, $metadata")

        if (startId == 0 && action != PushNotificationServiceEnums.IC_INITIALIZE.name) {
            Log.w(TAG, "Service was not properly started (startId=0), stopping to avoid crash")
            stopSelf()
            return START_NOT_STICKY
        }

        // Releases do not come through here: they are broadcasts (see releaseReceiver).
        return when (action) {
            PushNotificationServiceEnums.IC_INITIALIZE.name -> {
                if (metadata == null) {
                    Log.w(TAG, "onStartCommand: IC_INITIALIZE missing metadata, stopping")
                    stopSelf()
                    START_NOT_STICKY
                } else {
                    handleLaunch(metadata)
                }
            }

            // The buttons of the ringing notification only tell the connection service, which
            // owns the call; the release that follows ends this service.
            NotificationAction.Answer.action -> {
                val call = metadata ?: return ignoreWithoutMetadata(action)
                // Take the buttons away now rather than when the service is torn down, which on
                // a cold start is many seconds later.
                dropAnswerActions()
                callLifecycleHandler.reportAnswerToConnectionService(call)
                START_NOT_STICKY
            }

            NotificationAction.Decline.action -> {
                val call = metadata ?: return ignoreWithoutMetadata(action)
                callLifecycleHandler.reportDeclineToConnectionService(call)
                START_NOT_STICKY
            }

            else -> {
                handleUnknownAction(action)
            }
        }
    }

    private fun ignoreWithoutMetadata(action: String?): Int {
        Log.w(TAG, "onStartCommand: $action missing metadata")
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        Log.d(TAG, "onDestroy called")

        // Cancel both safety-net timeouts so they do not fire after a graceful stop.
        timeoutHandler.removeCallbacks(stopTimeoutRunnable)
        timeoutHandler.removeCallbacks(independentTimeoutRunnable)

        setRunning(false)
        releaseScreenWakeLock()
        unregisterReceiver(releaseReceiver)
        CallkeepCore.instance.removeConnectionEventListener(this)

        stopForeground(STOP_FOREGROUND_REMOVE)
        // Explicitly cancel the call-derived notification (ID ≥ 1000).
        // stopForeground(REMOVE) does not reliably remove the FGS notification on some
        // Samsung builds (Android 11), leaving buildSilent() or the ringing notification
        // lingering in the shade. cancelCurrentNotification() handles this explicitly.
        if (::incomingCallHandler.isInitialized) {
            incomingCallHandler.cancelCurrentNotification()
        }
        isolateHandler.cleanup()
        super.onDestroy()
        launchDeferred()
    }

    private fun launchDeferred() {
        val metadata = deferredLaunch ?: return
        deferredLaunch = null
        val context = applicationContext
        // Posted, not called here: a start made from onDestroy is attached to the record being
        // destroyed, which then stops without startForeground and the system kills the process
        // (ForegroundServiceDidNotStartInTimeException).
        Handler(Looper.getMainLooper()).post {
            // Shown only while it still rings: answered or ended meanwhile, it has nothing to ask.
            if (CallkeepCore.instance.getState(metadata.callId) != PCallkeepConnectionState.STATE_RINGING) {
                Log.i(TAG, "deferred ${metadata.callId} no longer rings, not shown")
                return@post
            }
            Log.i(TAG, "showing deferred ${metadata.callId}")
            start(context, metadata)
        }
    }

    fun establishFlutterCommunication(
        serviceApi: PDelegateBackgroundServiceFlutterApi,
        registerApi: PDelegateBackgroundRegisterFlutterApi,
    ) {
        callLifecycleHandler.apply {
            flutterApi =
                DefaultFlutterIsolateCommunicator(this@IncomingCallService, serviceApi, registerApi)
        }
        // On a cold-start Flutter engine, executeDartCallback() returns before Dart has run.
        // onStart() fires immediately and finds flutterApi == null, so syncPushIsolate is skipped.
        // This is the first point where Dart has registered its APIs and can accept the call data.
        if (!callDataSynced) {
            val data = callLifecycleHandler.currentCallData
            if (data != null) {
                callDataSynced = true
                Log.w(TAG, "establishFlutterCommunication: deferred sync for callId=${data.callId}")
                callLifecycleHandler.flutterApi?.syncPushIsolate(
                    data,
                    onSuccess = {
                        Log.d(TAG, "syncPushIsolate (deferred): success")
                        onSessionFinished(data.callId)
                    },
                    onFailure = { e -> Log.e(TAG, "syncPushIsolate (deferred): failed: $e") },
                )
            }
        }
    }

    /**
     * Replaces the ringing notification with the silent one once the call has been answered,
     * so the answer and decline buttons are no longer offered for a call that is already taken.
     *
     * Runs at most once. Skipped entirely after [handleRelease], which performs the same
     * transition on its way to stopping the service - repeating it there would cancel and
     * repost a notification for a service that is already going away.
     */
    private fun dropAnswerActions() {
        if (areAnswerActionsDropped || isReleased) return
        areAnswerActionsDropped = true
        Log.d(TAG, "dropAnswerActions: call answered, removing the notification actions")
        incomingCallHandler.dropIncomingCallActions()
    }

    /**
     * Gives up this service's notification once the active call has one of its own.
     *
     * Until that moment the notification has to stay: it is what holds this service in the
     * foreground, and it is the only thing on screen describing the call. Once the active-call
     * notification is up, keeping it means the user sees the same call twice for as long as the
     * app takes to finish starting - four seconds on a fast phone, fourteen on a slow one.
     *
     * The service itself keeps running until the connection is handed over; it simply stops
     * being a foreground service. That is safe here because the active-call service is now
     * holding the process in the foreground.
     *
     * Only for answered calls. A declined call never gets an active-call notification, and a
     * still-ringing one must keep its own.
     */
    private fun yieldNotificationToActiveCall() {
        if (!areAnswerActionsDropped || isReleased || hasYieldedNotification) return
        hasYieldedNotification = true
        Log.d(TAG, "yieldNotificationToActiveCall: active call has its own notification, dropping ours")
        incomingCallHandler.detachForegroundNotification()
    }

    /**
     * Takes on the call IC_INITIALIZE names: shows it, or - when it already ended before this
     * service learned it was its call - releases it without showing anything.
     */
    private fun handleLaunch(metadata: CallMetadata): Int {
        // The service handles one call at a time. If IC_INITIALIZE arrives while we are
        // still in the teardown window of a previous call (stopTimeoutRunnable pending),
        // accepting it would cancel the stop timer, overwrite currentCallData, and start
        // a second Flutter isolate on the same engine — causing FlutterEngine conflicts and
        // callRejectedBySystem from Telecom. Another call is kept and launched in a fresh
        // instance once this one is destroyed (onDestroy); a repeat of this call is ignored.
        if (isInitialized) {
            val current = callLifecycleHandler.currentCallData?.callId
            if (metadata.callId != current) {
                Log.i(TAG, "handleLaunch: busy with $current, ${metadata.callId} is shown once this service stops")
                deferredLaunch = metadata
            } else {
                Log.w(TAG, "handleLaunch: already initialized for $current, ignoring a repeated IC_INITIALIZE")
            }
            // This launch came through startForegroundService too. A service that already left
            // the foreground (its call answered) must enter it again before it stops.
            if (hasYieldedNotification) incomingCallHandler.returnToForegroundSilently()
            return START_NOT_STICKY
        }
        isInitialized = true

        // startForegroundService(IC_INITIALIZE) can be delivered after the call is already over;
        // the release that said so is waiting for it (see takeEarlyRelease).
        takeEarlyRelease(metadata.callId)?.let { return releaseWithoutShowing(metadata, it) }

        timeoutHandler.removeCallbacks(stopTimeoutRunnable)
        timeoutHandler.removeCallbacks(independentTimeoutRunnable)
        timeoutHandler.postDelayed(independentTimeoutRunnable, INDEPENDENT_SERVICE_TIMEOUT_MS)
        callLifecycleHandler.currentCallData = metadata.toPCallkeepIncomingCallData()
        // Acquire the screen WakeLock only when USE_FULL_SCREEN_INTENT is unavailable
        // (e.g. MIUI/HyperOS where the permission is denied by default).
        //
        // When FSI is granted, acquiring a WakeLock here wakes the device from Doze
        // *before* the FSI notification is posted. On an already-awake device, SystemUI
        // no longer fires FSI as part of a Doze-exit sequence — VoipCallMonitor
        // (Android 14+) then intercepts the notification and silently suppresses FSI
        // because self-managed connections are not tracked in its call registry.
        //
        // When FSI is unavailable the WakeLock is the only mechanism to turn the screen
        // on; the notification provides the call UI instead of a full-screen Activity.
        val fsiAvailable = isFullScreenIntentAvailable()
        Log.d(TAG, "handleLaunch: isFullScreenIntentAvailable=$fsiAvailable → ${if (fsiAvailable) "relying on FSI" else "acquiring WakeLock fallback"}")
        if (!fsiAvailable) {
            acquireScreenWakeLockIfNeeded()
        }
        incomingCallHandler.handle(metadata)
        // START_NOT_STICKY: if the OS kills this service after the incoming call is set up,
        // do not restart it. A restart would deliver a null intent — the current onStartCommand
        // handler has no fallback for that path and Android would kill the process with
        // ForegroundServiceDidNotStartInTimeException (startForeground never called within 5s).
        // The call context is lost either way, so restarting adds no value.
        return START_NOT_STICKY
    }

    /**
     * Ends a call that was over before this service learned it shows it, without it ever
     * appearing as ringing.
     */
    private fun releaseWithoutShowing(
        metadata: CallMetadata,
        release: IncomingCallRelease,
    ): Int {
        Log.w(TAG, "handleLaunch: pending release $release found for callId=${metadata.callId} — releasing immediately without showing UI")
        // Block any deferred syncPushIsolate from establishFlutterCommunication(). The call
        // is already in teardown; delivering it to Dart as a new incoming call would create
        // a zombie ActiveCall on the Dart side that was never set up natively.
        callDataSynced = true
        // startForeground() must be called within 5s of startForegroundService() on Android 12+.
        // show() satisfies this by posting a notification and calling startForeground(); it
        // gives the call to nobody - not to an isolate, not to the app. endRingingPhase()
        // immediately transitions it to a silent release notification, so the ringing UI is
        // never visible to the user.
        incomingCallHandler.show(metadata)
        callLifecycleHandler.currentCallData = metadata.toPCallkeepIncomingCallData()
        // No session ran for this call, so there is nobody to finish: stop at once.
        endRingingPhase()
        stop()
        return START_NOT_STICKY
    }

    /**
     * The one place that decides whether a release concerns this service.
     *
     * The release is broadcast on the end of any call - an outgoing or active one, a second
     * incoming call Telecom refused - and this service shows exactly one call. Acting on a
     * release for another call tore down the ringing call's notification, foreground state and
     * push session while that call was still ringing, so only a release naming the call on
     * screen is acted on. Senders must name their call; they need not know which call is shown.
     *
     * Before IC_INITIALIZE the service has no call yet: the release is kept with its reason in
     * [earlyReleases] and [handleLaunch] acts on it for the matching call.
     */
    private fun onReleaseRequested(
        callId: String,
        reason: IncomingCallRelease,
        endedBy: CallEndedBy,
    ) {
        when {
            shownCallId == null -> {
                Log.i(TAG, "release $reason for $callId before any call is shown: kept until IC_INITIALIZE")
                earlyReleases[callId] = reason
            }

            showsAnotherCall(callId) -> {
                Log.i(TAG, "release $reason for $callId ignored: this service shows $shownCallId")
            }

            else -> {
                handleRelease(reason, endedBy)
            }
        }
    }

    /**
     * The release that ended [callId] before this service learned it shows that call, if any.
     *
     * Two sources: a release broadcast this instance received before IC_INITIALIZE (with the
     * reason it was sent for), and the [PendingBroadcastQueue] entry ForegroundService.reportEndCall
     * posts when no service was running yet (always an end). Early releases for other calls are
     * dropped here: they concerned calls this service never showed.
     */
    internal fun takeEarlyRelease(callId: String): IncomingCallRelease? {
        val received = earlyReleases.remove(callId)
        earlyReleases.clear()
        val posted = PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey(callId))
        return received ?: IncomingCallRelease.IC_RELEASE_ENDED.takeIf { posted }
    }

    /**
     * The push session's callback has returned: everything it set out to do for [callId] is done,
     * and whatever it reported about the call stands. This service exists for that work, so it
     * stops now - the connection is left as the session left it, ended through reportEndCall or
     * alive for the engine that holds it. A late return of an earlier session must not touch the
     * call this service shows now.
     */
    internal fun onSessionFinished(callId: String?) {
        val shown = callLifecycleHandler.currentCallData?.callId
        if (callId != null && shown != null && shown != callId) {
            Log.i(TAG, "session finished for $callId ignored: this service shows $shown")
            return
        }
        if (isStopping) {
            Log.w(TAG, "session finished for ${callId ?: shown}: already stopping - the session outran its budget or a release")
            return
        }
        Log.i(TAG, "session finished for ${callId ?: shown}: stopping the service")
        endRingingPhase()
        stop()
    }

    /**
     * A release for the call this service shows, once. The ringing phase ends here; the service
     * does not: only the session's callback future stops it (see [onSessionFinished]), so a
     * record the session is still writing is not cut short. The release only tells the session
     * what happened - to end the call on the server ([IncomingCallRelease.IC_RELEASE_ENDED] for
     * an end nobody reported yet), or that the call is no longer its concern
     * ([IncomingCallRelease.IC_RELEASE_HANDED_OVER], or an end the app reported itself). A
     * session that cannot be reached has nothing to finish, and the service stops at once.
     * [endedBy] is who ended the call, for the session's performEndCall.
     */
    private fun handleRelease(
        reason: IncomingCallRelease,
        endedBy: CallEndedBy,
    ): Int {
        if (isReleased) {
            Log.w(TAG, "handleRelease: already released, ignoring duplicate invocation")
            return START_NOT_STICKY
        }
        endRingingPhase()
        val callId = callLifecycleHandler.currentCallData?.callId
        when {
            callId == null -> {
                Log.w(TAG, "handleRelease: no currentCallData, stopping")
                stop()
            }

            reason == IncomingCallRelease.IC_RELEASE_HANDED_OVER -> {
                callLifecycleHandler.performHandoff(CallMetadata(callId = callId))
            }

            // The app reported this end itself (reportEndCall), so it already knows: asking it
            // to end the call again would send the server a decline for a call it hung up.
            // Either way the call's id reservation is let go, as on the main path: a new attempt
            // of the same id (a blind transfer repeated) is otherwise refused as already pending.
            !CallkeepCore.instance.clearAndMarkEndCallDispatched(callId) -> {
                Log.i(TAG, "handleRelease: the app reported the end of $callId itself, not asking it to end the call")
                callLifecycleHandler.performHandoff(CallMetadata(callId = callId))
            }

            else -> {
                callLifecycleHandler.performEndCall(CallMetadata(callId = callId, endedBy = endedBy))
            }
        }
        return START_NOT_STICKY
    }

    /**
     * The ringing phase of the shown call is over, whichever way: the screen is let go of, the
     * notification goes silent, and the session gets [SESSION_FINISH_TIMEOUT_MS] to finish what
     * it started before the service stops without it.
     */
    private fun endRingingPhase() {
        if (isReleased) return
        isReleased = true
        // The ringing phase is over — release the wake lock immediately so the screen
        // is not held on for the full WAKELOCK_TIMEOUT_MS during post-call teardown.
        // onDestroy() keeps the lock as a final safety net in case this path is skipped.
        releaseScreenWakeLock()
        // Already silent if the call was answered - repeating the transition would cancel and
        // repost the same notification for a service that is on its way out.
        if (!areAnswerActionsDropped) {
            incomingCallHandler.releaseIncomingCallNotification()
        }
        timeoutHandler.removeCallbacks(independentTimeoutRunnable)
        timeoutHandler.removeCallbacks(stopTimeoutRunnable)
        timeoutHandler.postDelayed(stopTimeoutRunnable, SESSION_FINISH_TIMEOUT_MS)
    }

    private fun stop() {
        if (isStopping) return
        isStopping = true
        timeoutHandler.removeCallbacks(stopTimeoutRunnable)
        callLifecycleHandler.release()
    }

    private fun handleUnknownAction(action: String?): Int {
        Log.e(TAG, "Unknown or missing intent action: $action")
        return START_NOT_STICKY
    }

    /**
     * Returns true if the system will fire a full-screen intent for this app's notifications,
     * meaning the WakeLock is not needed to wake the screen.
     *
     * On Android 13 and below there is no VoipCallMonitor and no USE_FULL_SCREEN_INTENT
     * permission gate, but acquiring the WakeLock on those versions is harmless and keeps
     * the pre-existing behavior. Returning false here causes handleLaunch() to always acquire
     * the WakeLock on API < 34, which is intentional.
     *
     * On Android 14+ (API 34) the permission can be denied by OEM ROMs (MIUI/HyperOS).
     * When denied, canUseFullScreenIntent() returns false and we fall back to the WakeLock.
     */
    private fun isFullScreenIntentAvailable(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            Log.d(TAG, "isFullScreenIntentAvailable: SDK ${Build.VERSION.SDK_INT} < 34, returning false (WakeLock path)")
            return false
        }
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        val available = nm.canUseFullScreenIntent()
        Log.d(TAG, "isFullScreenIntentAvailable: SDK ${Build.VERSION.SDK_INT}, canUseFullScreenIntent=$available")
        return available
    }

    /**
     * Acquires a wake lock that turns on the screen when an incoming call arrives on
     * devices where USE_FULL_SCREEN_INTENT is unavailable (e.g. MIUI/HyperOS).
     *
     * SCREEN_BRIGHT_WAKE_LOCK | ACQUIRE_CAUSES_WAKEUP is required to physically turn the
     * screen on via PowerManager. On these devices the notification provides the call UI
     * instead of a full-screen Activity; the wake lock makes it visible.
     *
     * This must NOT be acquired before the FSI notification is posted on devices where
     * FSI is available. Waking the device from Doze first changes the timing so that
     * VoipCallMonitor (Android 14+) intercepts the FSI notification on an already-awake
     * device, preventing SystemUI from firing it as part of the Doze-exit sequence.
     *
     * The lock expires automatically after WAKELOCK_TIMEOUT_MS to prevent battery
     * drain if the release path is skipped.
     */
    @Suppress("DEPRECATION") // SCREEN_BRIGHT_WAKE_LOCK is deprecated but is the correct flag
    // for waking the screen; the modern alternative (FLAG_TURN_SCREEN_ON) requires an Activity.
    private fun acquireScreenWakeLockIfNeeded() {
        if (screenWakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        screenWakeLock =
            pm
                .newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                    WAKELOCK_TAG,
                ).also { it.acquire(WAKELOCK_TIMEOUT_MS) }
        Log.d(TAG, "Screen wake lock acquired")
    }

    private fun releaseScreenWakeLock() {
        screenWakeLock?.let {
            if (it.isHeld) {
                it.release()
                Log.d(TAG, "Screen wake lock released")
            }
        }
        screenWakeLock = null
    }

    companion object {
        private const val TAG = "IncomingCallService"

        // What a session gets to finish what it started (a missed-call record and its
        // notification) once callkeep no longer needs it, before the service stops without it.
        private const val SESSION_FINISH_TIMEOUT_MS = 10_000L
        private const val INDEPENDENT_SERVICE_TIMEOUT_MS = 60_000L
        private const val WAKELOCK_TIMEOUT_MS = 30_000L
        private const val WAKELOCK_TAG = "com.webtrit.callkeep:IncomingCallWakeLock"

        private fun releaseBroadcastPermission(context: Context) = "${context.packageName}.INTERNAL_BROADCAST"

        @Volatile
        var isRunning = false
            private set

        private fun setRunning(running: Boolean) {
            isRunning = running
        }

        fun start(
            context: Context,
            metadata: CallMetadata,
        ) {
            Log.d(TAG, "Starting IncomingCallService with metadata: $metadata")
            ContextCompat.startForegroundService(
                context,
                Intent(context, IncomingCallService::class.java).apply {
                    this.action = PushNotificationServiceEnums.IC_INITIALIZE.name
                    metadata.toBundle().let(::putExtras)
                },
            )
        }

        // Method is invoked when the connection is disconnected and the incoming call can be released.
        // Stopping the service immediately would destroy the isolate, which can be critical if the signaling layer
        // still needs to be notified about the disconnection.
        // Instead, we initiate communication with the Flutter side and delay stopping the service to ensure a graceful shutdown.
        //
        // [callId] is the call whose incoming phase is over. It is required: the service acts
        // only on a release for the call it shows (see onReleaseRequested).
        fun release(
            context: Context,
            callId: String,
            type: IncomingCallRelease,
            endedBy: CallEndedBy? = null,
        ) {
            // Deliver via broadcast instead of startService().
            // releaseReceiver is registered in onCreate() and unregistered in onDestroy(),
            // so it is alive only while the service is running. If the service has already
            // stopped the broadcast goes nowhere — no zombie restart, no placeholder
            // notification appearing after the call ends.
            //
            // sendInternalBroadcast() uses setPackage(packageName) + FLAG_RECEIVER_FOREGROUND,
            // so it crosses the :callkeep_core → main-process boundary safely and is
            // delivered only to this app.
            context.sendInternalBroadcast(
                type.name,
                releaseExtras(callId, endedBy),
                permission = releaseBroadcastPermission(context),
            )
            Log.d(TAG, "Release action $type for $callId initiated via broadcast.")
        }

        /**
         * Tells a running incoming-call service that the active call is now showing a
         * notification of its own, so this one is free to let go of hers.
         *
         * Sent the same way as the release actions: an internal broadcast reaches the service
         * only while it is alive, and goes nowhere once it has stopped.
         */
        fun notifyActiveCallVisible(context: Context) {
            context.sendInternalBroadcast(IC_ACTIVE_CALL_VISIBLE, permission = releaseBroadcastPermission(context))
        }

        internal const val IC_ACTIVE_CALL_VISIBLE = "IC_ACTIVE_CALL_VISIBLE"

        /** Who ended the released call, by [CallEndedBy.name]; absent when the sender did not know. */
        internal const val EXTRA_ENDED_BY = "IC_RELEASE_ENDED_BY"

        /** The extras of a release broadcast: the call it names and, when known, who ended it. */
        internal fun releaseExtras(
            callId: String,
            endedBy: CallEndedBy?,
        ): Bundle =
            Bundle().apply {
                putString(CallDataConst.CALL_ID, callId)
                endedBy?.let { putString(EXTRA_ENDED_BY, it.name) }
            }

        /** Who ended the call a release names; a release that does not say is the platform's. */
        internal fun releaseEndedBy(extras: Bundle?): CallEndedBy = CallEndedBy.fromNameOrSystem(extras?.getString(EXTRA_ENDED_BY))
    }
}

/**
 * What the incoming-call service does with its push session once the ringing phase is over.
 *
 * Named after the effect, not the cause: a call that was never answered can still be
 * [IC_RELEASE_HANDED_OVER] when nothing is left to tell the server.
 */
enum class IncomingCallRelease {
    /** Someone else owns the call now (the app took over, or there is nothing to end): stop without ending it. */
    IC_RELEASE_HANDED_OVER,

    /** The call is over: let the push isolate tell the server before the service stops. */
    IC_RELEASE_ENDED,
}

enum class PushNotificationServiceEnums {
    IC_INITIALIZE,
}

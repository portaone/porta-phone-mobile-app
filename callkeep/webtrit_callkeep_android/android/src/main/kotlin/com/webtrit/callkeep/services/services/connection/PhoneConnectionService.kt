package com.webtrit.callkeep.services.services.connection

import android.Manifest
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telecom.Connection
import android.telecom.ConnectionRequest
import android.telecom.ConnectionService
import android.telecom.DisconnectCause
import android.telecom.PhoneAccountHandle
import androidx.annotation.RequiresApi
import androidx.annotation.RequiresPermission
import com.webtrit.callkeep.PIncomingCallError
import com.webtrit.callkeep.PIncomingCallErrorEnum
import com.webtrit.callkeep.common.AssetCacheManager
import com.webtrit.callkeep.common.CallDataConst
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.common.Log
import com.webtrit.callkeep.common.TelephonyUtils
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallEndedBy
import com.webtrit.callkeep.models.CallGroup
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.models.FailureMetadata
import com.webtrit.callkeep.models.InvalidCallMetadataException
import com.webtrit.callkeep.services.broadcaster.CallCommandEvent
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.broadcaster.ConnectionEvent
import com.webtrit.callkeep.services.broadcaster.ConnectionServicePerformBroadcaster
import com.webtrit.callkeep.services.core.CallkeepCore
import com.webtrit.callkeep.services.services.connection.dispatchers.ConnectionLifecycleAction
import com.webtrit.callkeep.services.services.connection.dispatchers.PhoneConnectionServiceDispatcher
import com.webtrit.callkeep.services.services.foreground.ForegroundService

/**
 * `PhoneConnectionService` is a service class responsible for managing phone call connections
 * in the Webtrit CallKeep Android library. It handles incoming and outgoing calls,
 * call actions (answer, decline, mute, hold, etc.), and provides methods for interacting with
 * phone call connections.
 *
 * @constructor Creates a new instance of `PhoneConnectionService`.
 */
@RequiresApi(Build.VERSION_CODES.O)
class PhoneConnectionService : ConnectionService() {
    private lateinit var phoneConnectionServiceDispatcher: PhoneConnectionServiceDispatcher

    private val dispatcher: ConnectionServicePerformBroadcaster.DispatchHandle =
        ConnectionServicePerformBroadcaster.handle

    override fun onCreate() {
        super.onCreate()
        // Initialize ContextHolder for the :callkeep_core process. Each OS process has its own
        // JVM, so ContextHolder.init() called in the main process has no effect here.
        ContextHolder.init(applicationContext)
        Log.initFromContext(applicationContext)
        // Initialize AssetCacheManager for the :callkeep_core process so that
        // PhoneConnection.onShowIncomingCallUi() can resolve the custom ringtone asset
        // path via AssetCacheManager.getAsset(). Without this, AssetCacheManager.getAsset()
        // may throw IllegalStateException, which is caught inside getRingtone() and causes
        // a fallback to the system default ringtone.
        AssetCacheManager.init(applicationContext)

        val proximitySensorManager =
            ProximitySensorManager(applicationContext, PhoneConnectionConsts())

        phoneConnectionServiceDispatcher =
            PhoneConnectionServiceDispatcher(
                connectionManager,
                ::performEventHandle,
                proximitySensorManager,
            )
    }

    /**
     * Handles an event related to a call connection and dispatches it to the appropriate components.
     *
     * This method should be used to report events back to subscribers. If the connection reference
     * still exists, use it directly to handle the event. However, in cases where the connection
     * was destroyed due to concurrency (e.g., another component removed the connection before this
     * component tried to access it), this method serves as a proxy to forward the event via the
     * [PhoneConnectionServiceDispatcher].
     *
     * Using this proxy avoids potential freezes caused by unhandled async/await logic on the Flutter side.
     *
     * @param event The connection-related event to be handled.
     * @param data Optional call metadata associated with the event.
     */
    fun performEventHandle(
        event: ConnectionEvent,
        data: CallMetadata? = null,
    ) {
        Log.i(TAG, "performEventHandle: $event")
        dispatcher.dispatch(baseContext, event, data?.toBundle())
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        // Parse the intent into a typed command once, BEFORE the try, but without touching the
        // call metadata for commands that do not need it. This avoids the crash where
        // CallMetadata.fromBundle was eagerly invoked on empty Binder-delivered extras for the
        // no-extras lifecycle commands and threw an uncaught IllegalArgumentException.
        val command =
            intent?.let { PhoneServiceCommand.from(it) } ?: run {
                // Distinguish an unrecognised action from a known action whose required
                // callId/metadata is missing, so the log points at the actual failure.
                if (intent?.action?.let { ServiceAction.from(it) } != null) {
                    Log.w(TAG, "onStartCommand: action '${intent.action}' missing required callId/metadata, ignoring")
                } else {
                    Log.w(TAG, "onStartCommand: unknown or missing action '${intent?.action}', ignoring")
                }
                return START_NOT_STICKY
            }

        try {
            when (command) {
                // IPC commands from the main process — handled directly, not routed through the
                // call-connection dispatcher. Using startService (instead of broadcasts) guarantees
                // delivery even if the service is starting up: the intent is queued and processed
                // after onCreate() completes, so these handlers are always reachable.
                is PhoneServiceCommand.TearDown -> {
                    handleTearDownConnections()
                }

                is PhoneServiceCommand.Reserve -> {
                    handleReserveAnswer(command.callId)
                }

                is PhoneServiceCommand.CancelIncoming -> {
                    handleCancelIncomingCall(command.callId)
                }

                is PhoneServiceCommand.Clean -> {
                    handleCleanConnections()
                }

                is PhoneServiceCommand.ReleaseStrays -> {
                    handleReleaseStrayConnections(command.keepCallIds, command.startingCallId)
                }

                is PhoneServiceCommand.ReplayAudio -> {
                    handleReplayAudioState()
                }

                is PhoneServiceCommand.ReplayConnections -> {
                    handleReplayConnectionStates()
                }

                is PhoneServiceCommand.CallOp -> {
                    phoneConnectionServiceDispatcher.dispatch(command.action, command.metadata)
                }

                is PhoneServiceCommand.Group -> {
                    handleCallGroup(command.action, command.callIds)
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Exception $e with service action: ${intent.action},")
        }

        return START_NOT_STICKY
    }

    /**
     * Declares or withdraws the membership [callIds] have in the one group this backend keeps.
     *
     * Telecom is not told. A [android.telecom.Conference] would be the sanctioned way to say that
     * several connections are one thing, and it cannot be used here: Telecom masks
     * [Connection.PROPERTY_SELF_MANAGED] off any call it did not itself mark self-managed, and it
     * marks connections only - `CallsManager.createConferenceCall` never does - so a conference
     * built by this application arrives as an ordinary managed call, the default dialer is bound
     * to it, and the platform in-call screen draws the group. Its hang-up button then ends every
     * leg of a room from a screen the application does not own.
     *
     * What the conference bought is kept without it. Telecom holds one call to make another
     * active whether or not they are grouped; what the group changes is that the hold is answered
     * and goes no further, which is [PhoneConnection.isGrouped] and nothing else. The calls
     * themselves are untouched either way - a room's audio was never mixed on the device.
     *
     * A group needs two calls, so a membership smaller than that takes the group apart instead,
     * which is the same rule the standalone backend applies.
     */
    private fun handleCallGroup(
        action: ServiceAction,
        callIds: List<String>,
    ) {
        // An empty list names no group: a caller that computes no members must not
        // accidentally dissolve the current group.
        if (callIds.isEmpty()) return
        val named = callIds.mapNotNull { connectionManager.getConnection(it) }.map { it.callId }
        Log.i(TAG, "handleCallGroup: action=$action requested=$callIds resolved=${named.size}")
        // "telecom" is only a placeholder for membership calculations, not group identity.
        // This adapter consumes members only; MainProcessConnectionTracker owns the real id.
        val current = CallGroup.of("telecom", connectionManager.callGroup.members())
        val next =
            if (action == ServiceAction.UnsetCallGroup) {
                current.without(callIds)
            } else {
                // A non-empty declaration with no resolved calls ends the current group.
                if (named.isEmpty()) CallGroup.empty else current.declare(named) { "telecom" }
            }
        connectionManager.callGroup.apply(next.members)
    }

    /**
     * Creates an outgoing phone connection for a call and updates the call state based on the provided metadata.
     *
     * @param connectionManagerPhoneAccount The phone account handle for the connection manager.
     * @param request The connection request containing call information.
     * @return The created PhoneConnection object for the outgoing call.
     */
    override fun onCreateOutgoingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle,
        request: ConnectionRequest,
    ): Connection {
        // request.extras originates from our own placeOutgoingCall(metadata.toBundle()), so a
        // missing callId here is a "should never happen" invariant violation (e.g. Binder
        // truncation / framework edge case). Fail this one connection gracefully instead of
        // letting CallMetadata.fromBundle throw an uncaught IllegalArgumentException that would
        // crash the whole :callkeep_core process.
        val metadata =
            CallMetadata.fromBundleOrNull(request.extras) ?: run {
                Log.e(TAG, "onCreateOutgoingConnection: missing callId in request extras, rejecting")
                return Connection.createFailedConnection(DisconnectCause(DisconnectCause.ERROR))
            }

        // Check if a connection with the same call ID already exists.
        // If so, reject the new connection request to prevent conflicts.
        if (connectionManager.isConnectionAlreadyExists(metadata.callId)) {
            // Return a failed connection indicating the line is busy.
            return Connection.createFailedConnection(DisconnectCause(DisconnectCause.BUSY))
        }

        val connection =
            PhoneConnection.createOutgoingPhoneConnection(
                applicationContext,
                ::performEventHandle,
                metadata,
                ::disconnectConnection,
                connectionManager.callGroup,
            )
        connectionManager.addConnection(metadata.callId, connection)
        phoneConnectionServiceDispatcher.dispatchLifecycle(
            ConnectionLifecycleAction.ConnectionCreated,
            metadata,
        )

        // Telecom receives the connection only when this method returns. A task posted to this
        // thread's queue runs after the framework has handed the returned connection over, so it
        // is the first moment the call exists in Telecom with this connection attached - the
        // public counterpart of ConnectionService.onCreateConnectionComplete, which the SDK hides.
        // The connection may be gone by then without leaving the dialing state: a teardown
        // destroys connections and drops them from the registry without changing their state.
        // Only the connection still registered for this call is told it was taken.
        Handler(Looper.getMainLooper()).post {
            if (connectionManager.getConnection(metadata.callId) === connection) {
                connection.onAcceptedByTelecom()
            } else {
                Log.i(TAG, "onCreateOutgoingConnection: ${metadata.callId} no longer registered when Telecom took it")
            }
        }

        return connection
    }

    /**
     * Called when the creation of an outgoing connection fails. This method handles the failure by
     * notifying the TelephonyForegroundCallkeepApi about the failure and then calls the superclass
     * implementation.
     *
     * @param connectionManagerPhoneAccount The phone account handle for the connection manager.
     * @param request The connection request that failed.
     */
    override fun onCreateOutgoingConnectionFailed(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ) {
        val callMetadata = CallMetadata.fromBundleOrNull(request?.extras ?: Bundle.EMPTY)

        val failureContext = "onCreateOutgoingConnectionFailed"
        val failureMessage = "$failureContext: $connectionManagerPhoneAccount $request"
        val failureMetadata = FailureMetadata(callMetadata, failureMessage).toBundle()

        Log.e(TAG, failureMessage)

        dispatcher.dispatch(baseContext, CallLifecycleEvent.OutgoingFailure, failureMetadata)

        phoneConnectionServiceDispatcher.dispatchLifecycle(ConnectionLifecycleAction.ConnectionChanged)

        super.onCreateOutgoingConnectionFailed(connectionManagerPhoneAccount, request)
    }

    /**
     * Create an incoming connection and handle its initialization.
     *
     * @param connectionManagerPhoneAccount The phone account handle for the connection manager.
     * @param request The connection request containing extras.
     * @return The created Connection instance.
     */
    override fun onCreateIncomingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle,
        request: ConnectionRequest,
    ): Connection {
        // request.extras originates from our own addNewIncomingCall(metadata.toBundle()), so a
        // missing callId here is a "should never happen" invariant violation. Reject this one
        // connection instead of letting CallMetadata.fromBundle throw an uncaught
        // IllegalArgumentException that would crash the whole :callkeep_core process.
        val metadata =
            CallMetadata.fromBundleOrNull(request.extras) ?: run {
                Log.e(TAG, "onCreateIncomingConnection: missing callId in request extras, rejecting")
                return Connection.createFailedConnection(DisconnectCause(DisconnectCause.ERROR))
            }
        Log.i(TAG, "onCreateIncomingConnection: entry callId=${metadata.callId} account=$connectionManagerPhoneAccount")

        // This is where the pending slot is registered, and the only place that registers it in
        // this process: startIncomingCall reports the call straight to TelecomManager from the
        // reporting process, whose ConnectionManager is a different JVM instance, and Telecom then
        // binds this service and calls here on the main thread.
        //
        // Session cleanup or a final registration cancellation can precede Telecom creation.
        // Neither may be undone by a late callback.
        if (!connectionManager.addPendingForIncomingCall(metadata.callId)) {
            val reason = "Incoming registration already cancelled: callId=${metadata.callId}"
            Log.w(TAG, reason)
            // Returning a failed connection does not invoke onCreateIncomingConnectionFailed.
            // A restarted main process or dispatch-only client still needs this final result.
            dispatcher.dispatch(baseContext, CallLifecycleEvent.IncomingFailure, FailureMetadata(metadata, reason).toBundle())
            return Connection.createFailedConnection(DisconnectCause(DisconnectCause.LOCAL))
        }

        // Check if a connection with the same ID already exists.
        // This can occur if receivers from both the activity and the service
        // trigger the incoming call flow simultaneously.
        if (connectionManager.isConnectionAlreadyExists(metadata.callId)) {
            // Clean up pending state to avoid leaks — returning a failed Connection
            // does NOT trigger onCreateIncomingConnectionFailed.
            Log.w(TAG, "onCreateIncomingConnection: callId=${metadata.callId} — connection already exists, returning ERROR")
            connectionManager.removePending(metadata.callId)
            connectionManager.consumeAnswer(metadata.callId)
            return Connection.createFailedConnection(DisconnectCause(DisconnectCause.ERROR))
        }

        // Check if there is already an existing incoming connection.
        // If so, decline the new incoming connection to prevent conflicts in initializing the incoming call flow.
        if (connectionManager.isExistsIncomingConnection()) {
            // Clean up pending state to avoid leaks — returning a failed Connection
            // does NOT trigger onCreateIncomingConnectionFailed.
            Log.w(TAG, "onCreateIncomingConnection: callId=${metadata.callId} — another incoming connection already exists, returning BUSY")
            connectionManager.removePending(metadata.callId)
            connectionManager.consumeAnswer(metadata.callId)
            // Notify the main process that this call was rejected so it can clean
            // up its pending state. Without this, MainProcessConnectionTracker retains
            // the callId in pendingCallIds and a subsequent answerCall() sends a
            // ReserveAnswer that is never consumed (no onCreateIncomingConnection fires again).
            // This mirrors the HungUp path in onCreateIncomingConnectionFailed.
            dispatcher.dispatch(baseContext, CallLifecycleEvent.HungUp, metadata.toBundle())
            return Connection.createFailedConnection(DisconnectCause(DisconnectCause.BUSY))
        }

        val connection =
            PhoneConnection.createIncomingPhoneConnection(
                applicationContext,
                ::performEventHandle,
                metadata,
                ::disconnectConnection,
                connectionManager.callGroup,
            )

        // Remove from pendingCallIds first (independent of the answer-reservation check).
        // The call is no longer "pending" — it now has a live PhoneConnection object.
        // Removing it from pendingCallIds ensures that a subsequent reportNewIncomingCall
        // for the same callId (e.g. main process CallBloc arriving ~6 s after the push
        // isolate already answered the call) skips the pendingCallIds branch in
        // checkAndReservePending and correctly reaches the hasAnswered check, returning
        // CALL_ID_ALREADY_EXISTS_AND_ANSWERED instead of CALL_ID_ALREADY_EXISTS.
        connectionManager.removePending(metadata.callId)

        // Atomically register the connection and consume any deferred answer reserved by
        // handleReserveAnswer. Using a single lock operation prevents the race where
        // handleReserveAnswer checks getConnection (null) then onCreateIncomingConnection
        // adds the connection + consumeAnswer (false) then handleReserveAnswer reserves —
        // leaving the answer permanently stuck in pendingAnswers with no consumer.
        if (connectionManager.addConnectionAndConsumeAnswer(metadata.callId, connection)) {
            // Schedule onAnswer() for the next main-thread loop iteration, AFTER
            // onCreateIncomingConnection returns to Telecom. Calling setActive() inside
            // onCreateIncomingConnection races with Telecom's own handleCreateConnectionComplete:
            // Telecom resets the call to RINGING after the callback returns, so our setActive()
            // (sent before the return) is overwritten. By posting to the handler we guarantee
            // Telecom has finished its setup before we send setActive(), so a subsequent
            // addNewIncomingCall for a second call sees the first call as ACTIVE (not RINGING)
            // and does not cancel it with DISCONNECTED/CANCELED.
            Log.i(TAG, "onCreateIncomingConnection: scheduling deferred answer after Telecom setup for callId=${metadata.callId}")
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (connectionManager.getConnection(metadata.callId) !== connection) return@post
                Log.i(TAG, "onCreateIncomingConnection: applying deferred answer for callId=${metadata.callId}")
                connection.onAnswer()
            }
        } else {
            // Notify the main process that an incoming call is registered, deterministically at
            // creation time. Previously this was emitted later from PhoneConnection.onShowIncomingCallUi
            // (a system UI callback the framework schedules separately), which made delivery to
            // Flutter and the reportNewIncomingCall callback resolution depend on UI-show timing.
            //
            // Only the not-yet-answered branch emits it: a call with a consumed deferred answer is
            // being answered immediately (no incoming UI), so it is surfaced to Flutter via the
            // answer flow instead — matching the previous behaviour where onShowIncomingCallUi
            // (and therefore IncomingConnectionReported) did not fire for an immediately-answered call.
            performEventHandle(CallLifecycleEvent.IncomingConnectionReported, metadata)
        }

        phoneConnectionServiceDispatcher.dispatchLifecycle(
            ConnectionLifecycleAction.ConnectionCreated,
            metadata,
        )

        return connection
    }

    /**
     * Called when the creation of an incoming connection fails. This method handles the failure by
     * notifying the TelephonyForegroundCallkeepApi about the failure and then calls the superclass
     * implementation.
     *
     * @param connectionManagerPhoneAccount The phone account handle for the connection manager.
     * @param request The connection request that failed.
     */
    override fun onCreateIncomingConnectionFailed(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ) {
        val callMetadata = CallMetadata.fromBundleOrNull(request?.extras ?: Bundle.EMPTY)
        val callId = callMetadata?.callId

        callId?.let { connectionManager.removePending(it) }

        val failureContext = "onCreateIncomingConnectionFailed"
        val failureMessage = "$failureContext: callId=$callId account=$connectionManagerPhoneAccount"

        Log.e(TAG, "$failureMessage — Telecom rejected the incoming call registration")

        // One fact leaves this process: Telecom refused this callId. What to do about it is not
        // decided here, because nothing here can decide it - whether a reportNewIncomingCall is
        // still suspended on this call, and whether Flutter ever heard of it, is main-process
        // state, and this service runs in :callkeep_core with its own ConnectionManager instance.
        //
        // It used to be decided here, off isPending, which reads this process's pending set - a
        // set the reporting process filled in its own JVM. The answer was therefore always false,
        // the branch that would have reported the failure never ran, and the call was left to the
        // five-second confirmation timeout in the main process. Measured on the stand: the
        // refusal was known 4.98 s before the application heard of it.
        Log.i(TAG, "onCreateIncomingConnectionFailed: dispatching IncomingFailure for callId=$callId")
        dispatcher.dispatch(
            baseContext,
            CallLifecycleEvent.IncomingFailure,
            FailureMetadata(callMetadata, failureMessage).toBundle(),
        )

        phoneConnectionServiceDispatcher.dispatchLifecycle(ConnectionLifecycleAction.ConnectionChanged)

        super.onCreateIncomingConnectionFailed(connectionManagerPhoneAccount, request)
    }

    private fun disconnectConnection(connection: PhoneConnection) {
        Log.i(TAG, "disconnectConnection:: $connection")

        phoneConnectionServiceDispatcher.dispatchLifecycle(ConnectionLifecycleAction.ConnectionChanged)
    }

    private fun handleTearDownConnections() {
        Log.i(TAG, "handleTearDownConnections: hanging up all connections and cleaning up")
        val connections = connectionManager.getConnections()
        connections.forEach { connection ->
            runCatching { connection.hungUp(CallEndedBy.APP) }
                .onFailure { e -> Log.e(TAG, "handleTearDownConnections: hungUp failed for ${connection.callId}", e) }
        }
        connectionManager.cleanConnections()
        dispatcher.dispatch(baseContext, CallCommandEvent.TearDownComplete)
    }

    /**
     * Clears the way for an outgoing call the app is about to place: hangs up every connection
     * the app does not hold, then says so.
     *
     * The app names the calls it holds in [keepCallIds] and the call it is starting in
     * [startingCallId]. A connection can outlive the app's knowledge of it: the main process
     * dies and comes back with an empty tracker while this process, and Telecom, still have the
     * call. Telecom then answers the next outgoing call with a dialog of its own - "Placing
     * this call will end your call" - and calls nothing here until the person has answered it,
     * which the app can only see as a start that timed out.
     *
     * The call being started may itself be one of those connections: after such a restart the
     * app brings back a call the server still has, under the id it had. That connection is the
     * call, not a stray. It is left as it is and announced the way a new outgoing connection
     * is, so the app takes it instead of placing a second call with Telecom.
     *
     * Only this process can tell: the connections live here.
     */
    private fun handleReleaseStrayConnections(
        keepCallIds: List<String>,
        startingCallId: String?,
    ) {
        val connections = connectionManager.getConnections()
        val strays = connections.filter { it.callId !in keepCallIds && it.callId != startingCallId }
        if (strays.isNotEmpty()) {
            Log.w(TAG, "handleReleaseStrayConnections: hanging up ${strays.size} the app does not hold: ${strays.map { "${it.callId}/${it.state}" }}")
        }
        strays.forEach { connection ->
            runCatching { connection.hungUp(CallEndedBy.APP) }
                .onFailure { e -> Log.e(TAG, "handleReleaseStrayConnections: hungUp failed for ${connection.callId}", e) }
        }

        val existing = connections.find { it.callId == startingCallId }
        if (existing == null) {
            dispatcher.dispatch(baseContext, CallCommandEvent.StrayConnectionsReleased)
            return
        }

        Log.i(TAG, "handleReleaseStrayConnections: $startingCallId is already with Telecom, state=${existing.state}; taken as it is")
        performEventHandle(CallLifecycleEvent.OngoingCall, existing.currentMetadata)
        // The app records a call it is told of as dialing; this one may be further on.
        telecomConnectionState(existing.state)
            ?.takeIf { it != CallConnectionState.DISCONNECTED }
            ?.let { performEventHandle(CallLifecycleEvent.ConnectionStateChanged, existing.currentMetadata.copy(connectionState = it)) }
    }

    private fun handleCancelIncomingCall(callId: String) {
        Log.i(TAG, "Cancelling incoming registration: callId=$callId")
        connectionManager.cancelIncomingCall(callId)?.hungUp(CallEndedBy.APP)
        phoneConnectionServiceDispatcher.dispatchLifecycle(ConnectionLifecycleAction.ConnectionChanged)
    }

    private fun handleReserveAnswer(callId: String) {
        Log.i(TAG, "handleReserveAnswer: callId=$callId")
        // reserveOrGetConnectionToAnswer is atomic: it either returns the existing connection
        // for immediate answering, or reserves the deferred answer in pendingAnswers under
        // the same lock that addConnectionAndConsumeAnswer uses. This eliminates the race
        // where getConnection returns null, onCreateIncomingConnection adds the connection
        // and consumeAnswer returns false, then reserveAnswer adds to pendingAnswers
        // permanently (no consumer will ever drain it).
        val connection = connectionManager.reserveOrGetConnectionToAnswer(callId)
        if (connection != null) {
            Log.i(TAG, "handleReserveAnswer: connection exists, answering immediately for callId=$callId")
            connection.onAnswer()
        } else {
            Log.d(TAG, "handleReserveAnswer: no connection yet, deferred answer reserved for callId=$callId")
        }
    }

    private fun handleCleanConnections() {
        Log.i(TAG, "handleCleanConnections: clearing all connections")
        connectionManager.cleanConnections()
    }

    private fun handleReplayAudioState() {
        Log.i(TAG, "handleReplayAudioState: re-emitting audio state for all active connections")
        connectionManager.getConnections().forEach { it.forceUpdateAudioState() }
    }

    private fun handleReplayConnectionStates() {
        Log.i(TAG, "handleReplayConnectionStates: re-emitting lifecycle + connection state for active connections")
        connectionManager.getConnections().forEach { connection ->
            // Mirror the live Telecom state back into the main-process shadow tracker. On a cold
            // start the original onStateChanged fired before this process existed, so the state
            // (e.g. ACTIVE for a call answered via the notification button) is restored only here --
            // and reportNewIncomingCall's already-answered adoption reads getState() == STATE_ACTIVE.
            // markAnswered() is a guard only since the state-mirror refactor, so AnswerCall below no
            // longer repopulates connectionStates; this does. Live states only (DISCONNECTED stays
            // on the cause-carrying termination events).
            telecomConnectionState(connection.state)
                ?.takeIf { it != CallConnectionState.DISCONNECTED }
                ?.let { performEventHandle(CallLifecycleEvent.ConnectionStateChanged, connection.currentMetadata.copy(connectionState = it)) }

            // Re-deliver the call-setup event so a freshly attached delegate adopts/shows the call.
            when {
                connection.hasAnswered -> {
                    performEventHandle(CallLifecycleEvent.AnswerCall, CallMetadata(callId = connection.callId))
                }

                connection.state == Connection.STATE_RINGING -> {
                    // A still-ringing incoming call whose owning Flutter delegate is freshly attached
                    // (push->foreground isolate handoff or hot restart). The delegate that originally
                    // received IncomingConnectionReported is gone, so the new one has no record of this call.
                    // Re-deliver the full metadata so the main process seeds its call state BEFORE it
                    // processes signaling events (handshake/hangup). Without this the call lives only
                    // as a native connection and an incoming hangup is dropped (no matching ActiveCall).
                    performEventHandle(CallLifecycleEvent.ReplayIncomingCall, connection.currentMetadata)
                }
            }
        }
    }

    override fun onDestroy() {
        Log.i(TAG, "onDestroy")
        cleanupResources()
        super.onDestroy()
    }

    /**
     * Called when the user removes the application from the recent tasks list (swipes away the app).
     * This ensures that active connections are forcefully disconnected to remove the system call UI
     * and the service is stopped to prevent it from running as a zombie process.
     */
    override fun onTaskRemoved(rootIntent: Intent?) {
        Log.i(TAG, "onTaskRemoved: App swiped away. Force cleaning connections.")

        cleanupResources()
        stopSelf()

        super.onTaskRemoved(rootIntent)
    }

    /**
     * Dispatches a ServiceDestroyed lifecycle event to the dispatcher.
     *
     * This unifies the cleanup flow for both onDestroy and onTaskRemoved. Actual resource
     * release and disconnection of active calls are performed by the
     * phoneConnectionServiceDispatcher in response to the ServiceDestroyed event.
     */
    private fun cleanupResources() {
        phoneConnectionServiceDispatcher.dispatchLifecycle(ConnectionLifecycleAction.ServiceDestroyed)
    }

    companion object {
        private const val TAG = "PhoneConnectionService"

        /** Local name for [ConnectionManager.instance], which this service is the busiest user of. */
        private val connectionManager: ConnectionManager
            get() = ConnectionManager.instance

        fun startAnswerCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.AnswerCall, metadata)
        }

        fun startEstablishCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.EstablishCall, metadata)
        }

        fun startUpdateCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.UpdateCall, metadata)
        }

        fun startDeclineCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.DeclineCall, metadata)
        }

        fun cancelIncomingCall(
            context: Context,
            callId: String,
        ) {
            // Cancellation must reach the backend even if it has no connection yet. A refused
            // start is logged as a lost command, not reported as a successful native hangup.
            command(context, ServiceAction.CancelIncomingCall, Bundle().apply { putString(CallDataConst.CALL_ID, callId) }, "callId=$callId")
        }

        fun startHungUpCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.HungUpCall, metadata)
        }

        fun startSendDtmfCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.SendDTMF, metadata)
        }

        fun startMutingCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.Muting, metadata)
        }

        fun startHoldingCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.Holding, metadata)
        }

        fun startSpeaker(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.Speaker, metadata)
        }

        fun setAudioDevice(
            context: Context,
            metadata: CallMetadata,
        ) {
            communicate(context, ServiceAction.AudioDeviceSet, metadata)
        }

        fun tearDown(context: Context) = command(context, ServiceAction.TearDown)

        /**
         * Sends [ServiceAction.TearDownConnections]: the service hangs up every active
         * [PhoneConnection], calls [ConnectionManager.cleanConnections] and replies with
         * [CallCommandEvent.TearDownComplete]. If the command cannot be delivered, [command]
         * synthesises that reply so the caller does not wait out its ack timeout.
         */
        fun sendTearDownConnections(context: Context) = command(context, ServiceAction.TearDownConnections)

        /**
         * Sends [ServiceAction.ReleaseStrayConnections] ahead of the outgoing call
         * [startingCallId]: the service hangs up every connection whose id is neither that one
         * nor in [keepCallIds] and replies with [CallCommandEvent.StrayConnectionsReleased] -
         * or, when it already holds a connection for [startingCallId], with the
         * [CallLifecycleEvent.OngoingCall] of that connection. If the command cannot be
         * delivered, [command] synthesises the first reply, as it does for the tear-down.
         */
        fun sendReleaseStrayConnections(
            context: Context,
            keepCallIds: List<String>,
            startingCallId: String,
        ) = command(
            context,
            ServiceAction.ReleaseStrayConnections,
            Bundle().apply {
                putStringArray(CallDataConst.CALL_IDS, keepCallIds.toTypedArray())
                putString(CallDataConst.CALL_ID, startingCallId)
            },
            "startingCallId=$startingCallId keepCallIds=$keepCallIds",
        )

        /**
         * Sends [ServiceAction.ReserveAnswer] with [callId]: the service calls
         * [ConnectionManager.reserveAnswer] so the answer is applied when the connection for
         * [callId] is created. The connection does not exist yet when this is sent, which is the
         * point of it, and also why a lost one is a lost Answer tap rather than a no-op.
         */
        fun sendReserveAnswer(
            context: Context,
            callId: String,
        ) = command(context, ServiceAction.ReserveAnswer, CallMetadata(callId = callId).toBundle(), "callId=$callId")

        /**
         * Sends a [ServiceAction.CleanConnections] command to this service via [startService].
         *
         * Using an explicit [startService] intent (instead of a broadcast) prevents external apps
         * from injecting a fake CleanConnections command on API < 33 where broadcast receivers
         * registered without a permission are effectively exported.
         */
        fun sendCleanConnections(context: Context) = command(context, ServiceAction.CleanConnections)

        /**
         * Sends [ServiceAction.ReplayAudioState] to [PhoneConnectionService].
         * The service will call [PhoneConnection.forceUpdateAudioState] on all active connections,
         * which re-emits audio device and mute state broadcasts back to the main process.
         * Used by [ForegroundService.onDelegateSet] to restore Flutter UI after hot restart.
         */
        fun replayAudioState(context: Context) = command(context, ServiceAction.ReplayAudioState)

        /**
         * Sends [ServiceAction.ReplayConnectionStates] to [PhoneConnectionService].
         * The service will re-fire [CallLifecycleEvent.AnswerCall] for every connection whose
         * [PhoneConnection.hasAnswered] flag is true. This lets the main process
         * ([ForegroundService]) populate [MainProcessConnectionTracker.connectionStates] even
         * when it starts after the AnswerCall broadcast was originally emitted (cold-start race).
         */
        fun replayConnectionStates(context: Context) = command(context, ServiceAction.ReplayConnectionStates)

        /**
         * Handles new outgoing calls and starts the connection service if the service is not running.
         * For more information on system management of creating connection services,
         * refer to the [Android Telecom Framework Documentation](https://developer.android.com/reference/android/telecom/ConnectionService#implementing-connectionservice).
         *
         * @param metadata The [CallMetadata] for the incoming call.
         */
        @RequiresPermission(Manifest.permission.CALL_PHONE)
        fun startOutgoingCall(
            context: Context,
            metadata: CallMetadata,
        ) {
            Log.i(TAG, "onOutgoingCall, callId: ${metadata.callId}")

            val number =
                metadata.number
                    ?: throw InvalidCallMetadataException(
                        "startOutgoingCall: missing destination number for callId=${metadata.callId}",
                    )
            val telephonyUtils = TelephonyUtils(context)

            val uri: Uri = TelephonyUtils.buildOutgoingUri(number)

            // If there is already an active call not on hold, we terminate it and start a new one,
            // otherwise, we would encounter an exception when placing the outgoing call. A member
            // of a group is never that call: the group is what Telecom holds for the new one.
            connectionManager.getActiveConnection()?.takeUnless { it.isGrouped }?.let {
                Log.i(TAG, "onOutgoingCall, hung up previous call: $it")
                it.hungUp(CallEndedBy.APP)
            }

            telephonyUtils.placeOutgoingCall(uri, metadata)
        }

        /**
         * Handles new incoming calls and starts the connection service if the service is not running.
         * For more information on system management of creating connection services,
         * refer to the [Android Telecom Framework Documentation](https://developer.android.com/reference/android/telecom/ConnectionService#implementing-connectionservice).
         *
         * @param metadata The [CallMetadata] for the incoming call.
         */
        fun startIncomingCall(
            context: Context,
            metadata: CallMetadata,
            onSuccess: () -> Unit,
            onError: (PIncomingCallError?) -> Unit,
        ) {
            Log.i(TAG, "startIncomingCall: callId=${metadata.callId}")

            ConnectionManager.validateConnectionAddition(metadata = metadata, onSuccess = {
                // Report the incoming call straight to Telecom via TelecomManager.addNewIncomingCall.
                // The Telecom system server then binds our ConnectionService itself with
                // BIND_AUTO_CREATE, launching/reviving :callkeep_core even when an app-side
                // startService cannot - e.g. when an aggressive OEM power manager killed that process
                // and flagged it "process is bad" (startService then throws SecurityException and the
                // call is lost). onCreateIncomingConnection registers the pending slot itself.
                //
                // On a cold push the self-managed PhoneAccount may not be registered yet
                // (ForegroundService.registerPhoneAccountWithRetry still in flight), so on the first
                // failure we re-register and retry once before giving up.
                runCatching { TelephonyUtils(context).addNewIncomingCall(metadata) }
                    .recoverCatching {
                        Log.w(TAG, "startIncomingCall: addNewIncomingCall failed for callId=${metadata.callId}, re-registering PhoneAccount and retrying once", it)
                        TelephonyUtils(context).registerPhoneAccount()
                        TelephonyUtils(context).addNewIncomingCall(metadata)
                    }.onSuccess { onSuccess() }
                    .onFailure { e ->
                        Log.e(TAG, "startIncomingCall: addNewIncomingCall failed after re-register for callId=${metadata.callId}", e)
                        connectionManager.removePending(metadata.callId)
                        onError(PIncomingCallError(PIncomingCallErrorEnum.UNKNOWN))
                    }
            }, onError = { incomingCallError ->
                Log.w(TAG, "Incoming call rejected: ${incomingCallError.value}")
                onError(incomingCallError)
            })
        }

        /**
         * Sends a group membership to the connection service.
         *
         * Carries a plain array of ids rather than [CallMetadata], because membership belongs to
         * the group and not to any one call in it.
         */
        fun startCallGroup(
            context: Context,
            action: ServiceAction,
            callIds: List<String>,
        ) = command(context, action, Bundle().apply { putStringArray(CallDataConst.CALL_IDS, callIds.toTypedArray()) }, "callIds=$callIds")

        /**
         * Sends [action] to this service.
         *
         * An app-side startService here never starts the incoming-call flow - Telecom does that,
         * binding `:callkeep_core` itself when it reports a call - but it is an ordinary service
         * start otherwise and will bring the process up if it is not running. The system may
         * refuse it (background-start restrictions, an OEM throttle), and a refused command is
         * lost. What that costs is the command's own business: a lost
         * [ServiceAction.TearDownConnections] is acked here with [CallCommandEvent.TearDownComplete]
         * so [ForegroundService.tearDown] does not wait out its timeout, as
         * [StandaloneCallService.communicate] does on its side; every loss is logged with what it
         * carried. See docs/dual-process.md, "Explicit startService intents".
         *
         * [communicate] is the per-call counterpart: it acts on a call that exists by the time it
         * is sent, so it ends that call instead of letting it hang.
         */
        private fun command(
            context: Context,
            action: ServiceAction,
            extras: Bundle? = null,
            detail: String = "",
        ) {
            try {
                context.startService(intent(context, action, extras))
            } catch (e: Exception) {
                Log.w(TAG, "command: ${action.name} lost, startService refused ${detail.ifEmpty { "it" }}: $e")
                // The sender of either waits for the reply before it goes on.
                when (action) {
                    ServiceAction.TearDownConnections -> CallkeepCore.instance.notifyConnectionEvent(CallCommandEvent.TearDownComplete)
                    ServiceAction.ReleaseStrayConnections -> CallkeepCore.instance.notifyConnectionEvent(CallCommandEvent.StrayConnectionsReleased)
                    else -> Unit
                }
            }
        }

        private fun communicate(
            context: Context,
            action: ServiceAction,
            metadata: CallMetadata?,
        ) {
            try {
                context.startService(intent(context, action, metadata?.toBundle()))
            } catch (e: Exception) {
                val reportDispatcher = ConnectionServicePerformBroadcaster.handle

                // Fallback: failed to start PhoneConnectionService.
                // This may happen if the app is in the background, lacks sufficient permissions,
                // or the system restricts service launches (e.g., background start limitations).
                //
                // To avoid the call hanging indefinitely, we proactively finish the call
                // as "HungUp" to ensure consistent call termination on the UI side. A request's
                // initiator is kept: the end Flutter gets is the one that request asked for.
                reportDispatcher.dispatch(context, CallLifecycleEvent.HungUp, metadata?.toBundle())
                Log.d(TAG, "Failed to start service with action: ${action.name}, error: $e")
            }
        }

        private fun intent(
            context: Context,
            action: ServiceAction,
            extras: Bundle?,
        ) = Intent(context, PhoneConnectionService::class.java).apply {
            this.action = action.action
            extras?.let { putExtras(it) }
        }
    }
}

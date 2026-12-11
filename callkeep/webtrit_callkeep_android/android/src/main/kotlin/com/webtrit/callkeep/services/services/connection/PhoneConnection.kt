package com.webtrit.callkeep.services.services.connection

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.OutcomeReceiver
import android.os.ParcelUuid
import android.telecom.CallAudioState
import android.telecom.CallEndpoint
import android.telecom.CallEndpointException
import android.telecom.Connection
import android.telecom.DisconnectCause
import android.telecom.TelecomManager
import android.telecom.VideoProfile
import androidx.annotation.RequiresApi
import androidx.core.net.toUri
import com.webtrit.callkeep.common.ActivityHolder
import com.webtrit.callkeep.common.Log
import com.webtrit.callkeep.common.Platform
import com.webtrit.callkeep.common.StorageDelegate
import com.webtrit.callkeep.managers.AudioManager
import com.webtrit.callkeep.managers.NotificationManager
import com.webtrit.callkeep.models.AudioDevice
import com.webtrit.callkeep.models.AudioDeviceType
import com.webtrit.callkeep.models.CallConnection
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallEndedBy
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.broadcaster.CallMediaEvent
import com.webtrit.callkeep.services.services.connection.models.PerformDispatchHandle
import com.webtrit.callkeep.services.services.incoming_call.IncomingCallRelease
import java.util.concurrent.Executors

/**
 * Manages an individual phone connection, handling state transitions and audio routing.
 */
@RequiresApi(Build.VERSION_CODES.O)
class PhoneConnection internal constructor(
    private val context: Context,
    private val dispatcher: PerformDispatchHandle,
    metadata: CallMetadata,
    var onDisconnectCallback: (connection: PhoneConnection) -> Unit,
    private val callGroup: TelecomCallGroup,
    var timeout: ConnectionTimeout? = null,
    private val audioManager: AudioManager = AudioManager(context),
) : Connection() {
    internal val callConnection = CallConnection(metadata, initiallyMuted = false)
    private val metadata: CallMetadata get() = callConnection.metadata
    private val isMute: Boolean get() = callConnection.hasMute
    private var isHasSpeaker = false

    /**
     * The audio devices and the active device last passed on to the app. Telecom repeats the
     * same audio state (twice within 8 ms on Android 13), and each copy would reach the app as
     * an event of its own; only a change is passed on.
     */
    private var sentAudioDevices: List<Triple<AudioDeviceType, String?, String?>>? = null
    private var sentAudioDevice: Triple<AudioDeviceType, String?, String?>? = null

    /** The endpoint Telecom reported last (API 34+); it reports the same one twice in a row. */
    private var reportedEndpoint: Triple<Int, String, String>? = null

    /**
     * True when this connection explicitly set MODE_IN_COMMUNICATION because the OEM Telecom
     * (e.g. MIUI) skipped audio-focus setup for outgoing calls. Used to know whether we need
     * to reset the audio mode on disconnect.
     */
    private var audioModeForced = false

    /**
     * Audio focus request held alongside [audioModeForced], for the same OEM Telecom
     * workaround — released together with the forced mode reset on disconnect.
     */
    private var forcedAudioFocusRequest: AudioFocusRequest? = null

    /**
     * Tracks whether the speaker was manually disabled by the user.
     * Prevents automatic re-enabling during video calls.
     */
    private var isSpeakerManuallyDisabled = false

    /**
     * Prevents automatic speaker enforcement if the call originally started as audio-only.
     * This ensures mid-call video upgrades from the remote party do not force the speaker on.
     */
    private var preventAutoSpeakerEnforcement = false

    /**
     * Tracks a pending [CallEndpoint] change request, ensuring only one is active at a time.
     */
    @Volatile
    private var pendingEndpointRequest: CallEndpoint? = null
    private var availableCallEndpoints: List<CallEndpoint> = emptyList()
    private val notificationManager = NotificationManager()

    private var lastKnownState: Int? = null

    /**
     * Who asked this side to end the call ([hungUp], [declineCall]): the app on its own or on the
     * user's behalf. Set before the disconnect so [onDisconnect] can tell Flutter who ended the
     * call; null when the end did not come from a request (Telecom, a headset, a timeout).
     */
    private var endRequestedBy: CallEndedBy? = null

    /** Who ended the call, fixed by [onDisconnect]; a re-dispatched end repeats it. */
    private var endedBy: CallEndedBy? = null

    /**
     * The mute Telecom last reported for this call. It is the system's value, not the call's:
     * [changeMuteState] never reaches Telecom, so a call muted from the app still reads unmuted
     * here, and Telecom re-announces that stale value whenever it re-describes the call - a call
     * leaving a group, for one. Only a change of this value is somebody pressing mute on the
     * system's side (a headset button, a car); a repeat must not undo the app's own mute.
     */
    private var systemMute = false

    val callId: String
        get() = metadata.callId

    val displayName: String?
        get() = metadata.displayName

    val handle: com.webtrit.callkeep.models.CallHandle?
        get() = metadata.handle

    val hasVideo: Boolean
        get() = metadata.hasVideo ?: false

    val isSpeakerOnVideoEnabled: Boolean
        get() = metadata.speakerOnVideo ?: true

    val proximityEnabled: Boolean
        get() = metadata.proximityEnabled ?: false

    val hasMute: Boolean
        get() = isMute

    val hasHold: Boolean
        get() = state == STATE_HOLDING

    /**
     * Whether this call is part of a group, and therefore not something to hold on its own.
     *
     * Membership is ours to remember. Telecom is not told about the group at all: a
     * [android.telecom.Conference] built by a self-managed application is filed as an ordinary
     * managed call - Telecom masks [Connection.PROPERTY_SELF_MANAGED] off anything it did not
     * mark self-managed itself, and it marks connections, never conferences - so the default
     * dialer is bound to it and draws the group in the platform in-call screen, which is the one
     * thing a self-managed application owns itself. Membership is set by
     * [TelecomCallGroup.apply] and nowhere else.
     *
     * Telecom holds one call to make another active, so a member of a group is asked to hold
     * routinely. The request has to be answered - a connection that does not reach the state
     * Telecom asked for is disconnected a few seconds later with "did not reach the target state
     * in timeout window" - but it must not travel any further.
     *
     * Beyond Telecom's own bookkeeping the hold means nothing here. A room's audio is mixed away
     * from the device, so the leg carries the room whatever Telecom thinks of it, and telling the
     * application to hold it would take one participant out of a conversation nobody asked to
     * change. The same goes for a hold arriving from the application: a merged leg is not held on
     * its own from either direction, which is the rule the server states by refusing one.
     */
    var isGrouped: Boolean = false
        internal set

    val hasAnswered: Boolean get() = callConnection.hasAnswered

    /**
     * The current call metadata backing this connection. Exposed so [PhoneConnectionService] can
     * re-deliver a still-ringing incoming call (with its handle/displayName/video) to a freshly
     * attached Flutter delegate — see [com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent.ReplayIncomingCall].
     */
    val currentMetadata: CallMetadata
        get() = metadata

    init {
        audioModeIsVoip = true
        connectionProperties = PROPERTY_SELF_MANAGED
        // CAPABILITY_HOLD as well as CAPABILITY_SUPPORT_HOLD. The two are not synonyms:
        // SUPPORT_HOLD says the call supports being held, HOLD says it can be held RIGHT NOW.
        // Declaring only the first would be untrue here - onHold is implemented and answers with
        // setOnHold at any point of the call - so both belong on every connection this service
        // creates.
        //
        // Telecom arbitrates a new call against the active one along two different paths, and they
        // do not read the flags the same way:
        //
        //  * the legacy path, CallsManager.holdActiveCallForNewCall, asks CallsManager.canHold,
        //    which a ConnectionService call passes ONLY with CAPABILITY_HOLD (a transactional call
        //    gets by on SUPPORT_HOLD; connections created here are not transactional). When it
        //    answers false the same-source branch runs, and that branch does not swap the calls: it
        //    DISCONNECTS the first held call of this application ("Disconnect held call %s before
        //    holding active call %s"), so a call ends that nobody ended. Still current on OEM
        //    builds - a Xiaomi on Android 15 takes it;
        //  * the sequencing path, CallSequencingController.holdActiveCallForNewCallWithSequencing
        //    (Android 15 and newer), never consults canHold. It requests the hold and disconnects
        //    the call only if the hold does not arrive, which for these connections it always does.
        //
        // So the capability is not what keeps a call alive in the ordinary case: an incoming
        // cellular call answered over an active one holds that call either way, because the hold
        // is answered either way. What the capability does is make the statement true and keep the
        // lethal branch of the legacy path out of reach. That branch becomes reachable again the
        // moment anything makes a held connection active while another one is active - which is
        // how a leg of a call group was lost twice while grouping was being built, 20 ms and 12 ms
        // after setActive. Do not drop the flag to "simplify" the pair.
        connectionCapabilities = CAPABILITY_MUTE or CAPABILITY_SUPPORT_HOLD or CAPABILITY_HOLD

        setInitializing()
        updateData(metadata)
    }

    /**
     * Transitions the connection to an active state and ensures the UI is visible.
     */
    fun establish() {
        logger.d("Establishing connection for callId: $callId")
        context.startActivity(Platform.getLaunchActivity(context))
        activate()
    }

    /**
     * Makes this call active, standing a call group aside first when this call is not in it.
     *
     * Telecom arbitrates whenever a call goes active while another call of ours is: it holds the
     * active one, and on some builds (EMUI 12, measured) it disconnects a call of ours that is
     * already on hold to make room - a member of a room held since before the merge, which the
     * room then loses. With every member held first there is no active call of ours to arbitrate
     * with. The members are held in Telecom's books only (see [isGrouped]); this call goes active
     * a moment later, once Telecom's focus has left them.
     */
    private fun activate() {
        if (isGrouped || !callGroup.hold()) {
            setActive()
            return
        }
        callGroup.activateAfterFocusSettles(this)
    }

    /**
     * Synchronizes the internal mute state and notifies the application.
     */
    fun changeMuteState(muted: Boolean) {
        logger.d("Changing mute state to: $muted for callId: $callId")
        callConnection.setMuted(muted)
        dispatcher(CallMediaEvent.AudioMuting, metadata.copy(hasMute = this.isMute))
    }

    /**
     * Invoked by the system when the incoming call interface should be displayed.
     *
     * Presentation only: post the incoming-call notification and start the ringtone (or a soft
     * call-waiting tone when another call is already active/held — the full TYPE_RINGTONE routes
     * through the earpiece at full volume during a call and can hurt with the phone to the ear,
     * WT-1388).
     *
     * The control-plane notification to the main process (IncomingConnectionReported) is NOT emitted
     * here. It is dispatched deterministically from [PhoneConnectionService.onCreateIncomingConnection]
     * when the connection is created, so it does not depend on this system UI callback's timing
     * (which the framework schedules separately and which is skipped for an immediately-answered call).
     */
    override fun onShowIncomingCallUi() {
        if (state == STATE_DISCONNECTED) return
        logger.d("Showing incoming call UI for callId: $callId")
        notificationManager.showIncomingCallNotification(metadata)
        if (ConnectionManager.instance.hasActiveOrHoldingConnection()) {
            logger.d("Active call detected — playing call-waiting tone instead of ringtone for callId: $callId")
            audioManager.startCallWaitingTone()
        } else {
            audioManager.startRingtone(metadata.ringtonePath)
        }
    }

    /**
     * Invoked by Telecom when the user presses a volume key during an incoming call.
     *
     * For self-managed calls, Telecom does not control the ringtone directly — it delegates
     * silence requests to the app via this callback. Without this override the ringtone keeps
     * playing regardless of volume key presses (confirmed on Xiaomi/MIUI and Samsung/One UI,
     * Android 11, WT-1300).
     */
    override fun onSilence() {
        logger.d("Silencing ringtone for callId: $callId")
        audioManager.stopRingtone()
        audioManager.stopCallWaitingTone()
    }

    /**
     * Handles the transition when a user accepts an incoming call.
     */
    override fun onAnswer() {
        if (state == STATE_DISCONNECTED) return
        logger.i("Answering call: callId=${metadata.callId}")
        logger.d("Answering call: $metadata")
        super.onAnswer()
        callConnection.answer()
        activate()
        dispatcher(CallLifecycleEvent.AnswerCall, metadata)
        ActivityHolder.start(context)
    }

    /**
     * Handles the transition when a user rejects an incoming call.
     */
    override fun onReject() {
        logger.i("Rejecting call: $callId")
        super.onReject()
        terminateWithCause(DisconnectCause(DisconnectCause.REJECTED))
    }

    /**
     * Performs final cleanup when the connection is terminated.
     */
    override fun onDisconnect() {
        logger.d("Disconnecting call: $callId")
        super.onDisconnect()
        callConnection.transitionTo(CallConnectionState.DISCONNECTED)
        val endedBy = endedByFor(endRequestedBy, disconnectCause)
        this.endedBy = endedBy
        logger.d("onDisconnect: callId=$callId cause=${disconnectCause?.code} endedBy=$endedBy")

        timeout?.cancel()
        notificationManager.cancelIncomingNotification(
            callId,
            if (hasAnswered) IncomingCallRelease.IC_RELEASE_HANDED_OVER else IncomingCallRelease.IC_RELEASE_ENDED,
            endedBy,
        )
        notificationManager.cancelActiveCallNotification(callId)
        audioManager.stopRingtone()
        audioManager.stopCallWaitingTone()

        dispatcher(eventForDisconnectCause(disconnectCause), metadata.copy(endedBy = endedBy))
        onDisconnectCallback.invoke(this)

        // If we forced MODE_IN_COMMUNICATION in onActiveConnection(), restore NORMAL mode now
        // that this call is gone. Only reset if no other active/holding calls remain so we
        // don't disrupt a concurrent call that also needs the VoIP audio path.
        if (audioModeForced && !ConnectionManager.instance.hasActiveOrHoldingConnection()) {
            val sysAm = context.getSystemService(android.content.Context.AUDIO_SERVICE) as android.media.AudioManager
            sysAm.mode = android.media.AudioManager.MODE_NORMAL
            logger.d("onDisconnect: reset audio mode to MODE_NORMAL (last active call ended)")

            forcedAudioFocusRequest?.let {
                sysAm.abandonAudioFocusRequest(it)
                logger.d("onDisconnect: abandoned call audio focus (OEM workaround)")
            }
            forcedAudioFocusRequest = null
        }
        audioModeForced = false

        destroy()
    }

    /**
     * Updates the internal state to reflect a held call.
     */
    override fun onHold() {
        logger.d("Putting call on hold: $callId")
        super.onHold()
        // A resume of this call still waiting for Telecom's focus is over: the call is held again.
        callGroup.cancelActivation(this)
        setOnHold()
        if (isGrouped) {
            logger.i("onHold: $callId is in a group, Telecom is answered but the application is not told")
            return
        }
        callConnection.setHeld(true)
        dispatcher(CallMediaEvent.ConnectionHolding, metadata.copy(hasHold = true))
    }

    /**
     * Resumes the call from a held state.
     */
    override fun onUnhold() {
        logger.d("Taking call off hold: $callId")
        super.onUnhold()
        if (isGrouped) {
            setActive()
            logger.i("onUnhold: $callId is in a group, Telecom is answered but the application is not told")
            return
        }
        activate()
        callConnection.setHeld(false)
        dispatcher(CallMediaEvent.ConnectionHolding, metadata.copy(hasHold = false))
    }

    /**
     * Dispatches a DTMF tone event to the application.
     */
    override fun onPlayDtmfTone(c: Char) {
        logger.d("Playing DTMF tone: $c for callId: $callId")
        super.onPlayDtmfTone(c)
        dispatcher(CallMediaEvent.SentDTMF, metadata.copy(dualToneMultiFrequency = c))
    }

    /**
     * Orchestrates logical transitions based on the underlying Telecom state.
     */
    override fun onStateChanged(state: Int) {
        val stateText =
            when (state) {
                STATE_NEW -> "NEW"
                STATE_DIALING -> "DIALING"
                STATE_RINGING -> "RINGING"
                STATE_HOLDING -> "HOLDING"
                STATE_ACTIVE -> "ACTIVE"
                STATE_DISCONNECTED -> "DISCONNECTED"
                else -> "UNKNOWN($state)"
            }
        logger.v("Connection state is now: $stateText for callId: $callId")
        super.onStateChanged(state)
        val wasGrouped = isGrouped
        if (state == STATE_DISCONNECTED) callGroup.cancelActivation(this)
        val observed = telecomConnectionState(state)
        if (observed != null && (!isGrouped || (state != STATE_ACTIVE && state != STATE_HOLDING))) {
            callConnection.transitionTo(observed)
        }
        handleConnectionTimeout(state)
        if (state == STATE_DISCONNECTED && isGrouped) {
            // An ended call leaves its group, and a group left with one call is no group.
            callGroup.release(this)
        }

        if (lastKnownState == STATE_NEW && state == STATE_DIALING) {
            onDialing()
        }

        // Core Fix: Ensure onActiveConnection is called when transitioning from transient states (DIALING/RINGING) to ACTIVE and ignore Hold -> Unhold
        if ((lastKnownState == STATE_DIALING || lastKnownState == STATE_RINGING) && state == STATE_ACTIVE) {
            onActiveConnection()
        }

        // Mirror the authoritative Telecom state to the main process: the shadow state mirrors the
        // real connection state instead of inferring a fixed value per lifecycle event. Live states
        // only -- terminal DISCONNECTED stays on the cause-carrying termination events
        // (onDisconnect -> HungUp/DeclineCall), which preserve the DisconnectCause.
        telecomConnectionState(state)
            ?.takeIf { it != CallConnectionState.DISCONNECTED }
            ?.let { dispatcher(CallLifecycleEvent.ConnectionStateChanged, metadata.copy(connectionState = it)) }

        // A call outside the group gave up being active: the group may take the place back.
        if (!wasGrouped && lastKnownState == STATE_ACTIVE && (state == STATE_HOLDING || state == STATE_DISCONNECTED)) {
            callGroup.resumeLater()
        }

        lastKnownState = state
    }

    /**
     * Manages automatic disconnection logic if the call stays in transient states too long.
     */
    private fun handleConnectionTimeout(state: Int) {
        if (state in timeout?.states.orEmpty()) {
            timeout?.start(::onTimeoutTriggered)
        } else {
            timeout?.cancel()
        }
    }

    /**
     * Executed when the [ConnectionTimeout] timer elapses.
     */
    private fun onTimeoutTriggered() {
        logger.w("Timeout reached for callId: $callId")
        terminateWithCause(DisconnectCause(DisconnectCause.CANCELED, "Timeout reached"))
    }

    private fun dispatchAudioDevices(devices: List<AudioDevice>) {
        val sent = devices.map { Triple(it.type, it.name, it.id) }
        if (sent == sentAudioDevices) return
        sentAudioDevices = sent
        dispatcher(CallMediaEvent.AudioDevicesUpdate, metadata.copy(audioDevices = devices))
    }

    private fun dispatchAudioDevice(device: AudioDevice) {
        val sent = Triple(device.type, device.name, device.id)
        if (sent == sentAudioDevice) return
        sentAudioDevice = sent
        dispatcher(CallMediaEvent.AudioDeviceSet, metadata.copy(audioDevice = device))
    }

    /**
     * Handles audio routing changes for Android versions below API 34.
     */
    @Deprecated("Deprecated in Java")
    override fun onCallAudioStateChanged(state: CallAudioState?) {
        super.onCallAudioStateChanged(state)
        logger.d("Legacy audio state changed: $state")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return

        val audioDevices = state?.supportedRouteMask?.let(::mapSupportedRoutes) ?: emptyList()
        dispatchAudioDevices(audioDevices)

        val currentDevice = state?.route?.let(::mapRouteToAudioDevice) ?: AudioDevice(AudioDeviceType.UNKNOWN)
        dispatchAudioDevice(currentDevice)
    }

    /**
     * Refreshes the audio state and endpoints for the application layer.
     */
    fun forceUpdateAudioState() {
        logger.d("Force updating audio state for callId: $callId")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            updateModernAudioState()
        } else {
            val state = callAudioState
            if (state != null) {
                onCallAudioStateChanged(state)
            } else {
                // Fallback for OEM Telecom implementations (e.g. MIUI Android 12) that do not
                // call setCallAudioState for outgoing self-managed calls. On AOSP, the
                // CallAudioRouteStateMachine.resendSystemAudioState() seeds this during call
                // setup; MIUI's MiuiCallsManager skips that step for outgoing calls.
                dispatchFallbackAudioState()
            }
        }
    }

    /**
     * Builds and dispatches audio device information from [android.media.AudioManager] directly.
     *
     * Used as a fallback when [callAudioState] was never set by the Telecom framework (e.g.
     * on MIUI Android 12 for outgoing calls). Earpiece and Speaker are always present on a
     * phone; wired and Bluetooth headsets are detected via input-device availability.
     */
    private fun dispatchFallbackAudioState() {
        logger.w("dispatchFallbackAudioState: callAudioState not set by system — building device list from AudioManager")
        val supportedDevices =
            buildList {
                if (audioManager.isSupportEarpiese()) add(AudioDevice(AudioDeviceType.EARPIECE))
                if (audioManager.isSupportSpeakerphone()) add(AudioDevice(AudioDeviceType.SPEAKER))
                if (audioManager.isWiredHeadsetConnected()) add(AudioDevice(AudioDeviceType.WIRED_HEADSET))
                if (audioManager.isBluetoothConnected()) add(AudioDevice(AudioDeviceType.BLUETOOTH))
            }
        dispatchAudioDevices(supportedDevices)

        val currentDevice =
            when {
                audioManager.isBluetoothConnected() -> AudioDevice(AudioDeviceType.BLUETOOTH)
                audioManager.isWiredHeadsetConnected() -> AudioDevice(AudioDeviceType.WIRED_HEADSET)
                audioManager.isSpeakerphoneOn() -> AudioDevice(AudioDeviceType.SPEAKER)
                else -> AudioDevice(AudioDeviceType.EARPIECE)
            }
        dispatchAudioDevice(currentDevice)
    }

    /**
     * Triggers modern endpoint updates for API 34+.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun updateModernAudioState() {
        val endpoint = currentCallEndpoint ?: return
        onCallEndpointChanged(endpoint)
        if (availableCallEndpoints.isNotEmpty()) {
            onAvailableCallEndpointsChanged(availableCallEndpoints)
        }
        dispatcher(CallMediaEvent.AudioMuting, metadata.copy(hasMute = isMute))
    }

    /**
     * Updates available audio destinations for API 34+.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    override fun onAvailableCallEndpointsChanged(callEndpoints: List<CallEndpoint>) {
        super.onAvailableCallEndpointsChanged(callEndpoints)
        logger.d("Available call endpoints changed: $callEndpoints")
        availableCallEndpoints = callEndpoints

        val devices = callEndpoints.map(::mapEndpointToAudioDevice)
        dispatchAudioDevices(devices)

        enforceVideoSpeakerLogic()
    }

    /**
     * Updates the currently active audio destination for API 34+.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    override fun onCallEndpointChanged(callEndpoint: CallEndpoint) {
        super.onCallEndpointChanged(callEndpoint)
        val reported = Triple(callEndpoint.endpointType, callEndpoint.endpointName.toString(), callEndpoint.identifier.toString())
        if (reported == reportedEndpoint) {
            logger.d("Call endpoint repeated: $callEndpoint")
        } else {
            reportedEndpoint = reported
            logger.i("Call endpoint changed to: $callEndpoint")
        }
        val device = mapEndpointToAudioDevice(callEndpoint)
        dispatchAudioDevice(device)

        isHasSpeaker = callEndpoint.endpointType == CallEndpoint.TYPE_SPEAKER
        // Guard against the system automatically switching back to Earpiece/Wired.
        // If the system forces a switch during a video call, we force it back.
        enforceVideoSpeakerLogic()
    }

    /**
     * Syncs system mute state changes for API 34+. Only a change of the system's value is
     * applied; see [systemMute] for why a repeat is ignored.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    override fun onMuteStateChanged(isMuted: Boolean) {
        super.onMuteStateChanged(isMuted)
        if (isMuted == systemMute) {
            logger.d("Mute state repeated via system: $isMuted, call keeps mute: $isMute")
            return
        }
        systemMute = isMuted
        logger.d("Mute state changed via system: $isMuted")
        callConnection.setMuted(isMuted)
        dispatcher(CallMediaEvent.AudioMuting, metadata.copy(hasMute = isMute))
    }

    /**
     * Requests a change to a specific audio device.
     */
    fun setAudioDevice(device: AudioDevice) {
        logger.i("Setting audio device: $device for callId: $callId")

        isSpeakerManuallyDisabled = device.type != AudioDeviceType.SPEAKER

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val deviceId = device.id
            if (deviceId == null) {
                logger.e("Cannot set audio device: null device id. Requested device: $device, callId: $callId")
                return
            }

            val endpoint =
                availableCallEndpoints.firstOrNull {
                    it.identifier == ParcelUuid.fromString(deviceId)
                }

            if (endpoint != null) {
                performEndpointChange(endpoint)
            } else {
                logger.e(
                    "No suitable call endpoint found for the current audio state. Requested device: $device, callId: $callId",
                )
            }
        } else {
            val targetRoute = mapDeviceTypeToRoute(device.type)
            setAudioRoute(targetRoute)

            // MIUI Android 12 (and similar OEM Telecom implementations) silently ignores
            // setAudioRoute() — both for outgoing calls (where callAudioState is always null)
            // and for incoming calls after hold/unhold (where MIUI re-seeds callAudioState
            // when ACTIVE is re-confirmed, making callAudioState non-null, yet still ignores
            // setAudioRoute()). Always bypass Telecom and route directly via AudioManager.
            // On AOSP, setAudioRoute() works and onCallAudioStateChanged fires authoritatively
            // to override the proactive dispatch below — idempotent.

            directRouteAudioDevice(device.type)
            dispatchAudioDevice(device)
            isHasSpeaker = device.type == AudioDeviceType.SPEAKER
        }
    }

    /**
     * Toggles the speakerphone state.
     *
     * Consolidates logic for selecting the appropriate audio device based on whether
     * the speaker is being enabled or disabled, handling both Legacy and Modern (API 34+) paths.
     */
    fun toggleSpeaker(isActive: Boolean) {
        logger.d("Toggling speaker state: $isActive for callId: $callId")

        isSpeakerManuallyDisabled = !isActive

        val targetDevice: AudioDevice? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                findSpeakerEndpoint(isActive)?.let(::mapEndpointToAudioDevice)
            } else {
                val route = determineLegacyRoute(isActive)
                mapRouteToAudioDevice(route)
            }

        if (targetDevice != null) {
            setAudioDevice(targetDevice)
        } else {
            logger.w("Could not resolve target device for speaker state: $isActive")
        }
    }

    /**
     * Centralized logic to enforce speakerphone for video calls.
     * Checks requirements: Video enabled, not ringing, and NO Bluetooth connected.
     */
    private fun enforceVideoSpeakerLogic() {
        logger.d(
            "enforceVideoSpeakerLogic: CHECKING... [hasVideo=$hasVideo, state=$state, isSpeakerOnVideoEnabled=$isSpeakerOnVideoEnabled, isHasSpeaker=$isHasSpeaker]",
        )

        // Exit immediately if this behavior is disabled in metadata
        if (!isSpeakerOnVideoEnabled) {
            logger.d("enforceVideoSpeakerLogic: SKIP -> Feature disabled in metadata (isSpeakerOnVideoEnabled=false)")
            return
        }

        // Must be video, must not be just ringing (incoming)
        if (!hasVideo || state == STATE_RINGING) {
            logger.d(
                "enforceVideoSpeakerLogic: SKIP -> Condition failed: hasVideo=$hasVideo (needs true) OR state=$state (needs != STATE_RINGING/2)",
            )
            return
        }

        // Prevent log warning on API 34 if endpoints aren't loaded yet
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE && availableCallEndpoints.isEmpty()) {
            logger.d("enforceVideoSpeakerLogic: SKIP -> API 34+ and endpoints not loaded yet")
            return
        }

        // Bluetooth Guard: If Bluetooth is available/connected, prefer it over Speaker.
        if (isBluetoothAvailable()) {
            logger.d("enforceVideoSpeakerLogic: SKIP -> Bluetooth device detected.")
            return
        }

        // Guard: If the call originally started as an audio-only session, we must not
        // abruptly switch to the speakerphone when a remote video upgrade occurs.
        // The user is likely still holding the phone to their ear.
        if (preventAutoSpeakerEnforcement) {
            logger.d("enforceVideoSpeakerLogic: SKIP -> Call started as audio. Ignoring mid-call video upgrade.")
            return
        }

        if (isSpeakerManuallyDisabled) {
            logger.d("enforceVideoSpeakerLogic: SKIP -> User manually disabled speaker")
            return
        }

        if (!isHasSpeaker) {
            logger.i("enforceVideoSpeakerLogic: ACTION -> Enforcing speaker for video call. State: $state")
            toggleSpeaker(true)
        } else {
            logger.d("enforceVideoSpeakerLogic: SKIP -> Speaker is already active (isHasSpeaker=true)")
        }
    }

    /**
     * Helper to detect if a Bluetooth audio device is available/connected.
     */
    private fun isBluetoothAvailable(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // API 34+: Check if any endpoint is Bluetooth
            availableCallEndpoints.any { it.endpointType == CallEndpoint.TYPE_BLUETOOTH }
        } else {
            // Legacy: Check supported routes from CallAudioState
            val supportedMask = callAudioState?.supportedRouteMask ?: 0
            (supportedMask and CallAudioState.ROUTE_BLUETOOTH) != 0
        }

    /**
     * Updates call identity and visual parameters.
     */
    fun updateData(requestCallMetadata: CallMetadata) {
        logger.d(
            "updateData called with: hasVideo=${requestCallMetadata.hasVideo}, speakerOnVideo=${requestCallMetadata.speakerOnVideo}",
        )

        val previousHasVideo = metadata.hasVideo

        callConnection.updateMetadata(requestCallMetadata)
        extras = metadata.toBundle()

        val number = metadata.number
        if (number != null) {
            setAddress(number.toUri(), TelecomManager.PRESENTATION_ALLOWED)
        } else {
            // No real number to present; mark the address as unknown rather than
            // surfacing a placeholder string as the caller's phone number.
            setAddress(null, TelecomManager.PRESENTATION_UNKNOWN)
        }

        val name = metadata.name
        if (name != null) {
            setCallerDisplayName(name, TelecomManager.PRESENTATION_ALLOWED)
        } else {
            // No display name or number to show; let the Telecom UI render its own
            // "unknown" label rather than a fabricated placeholder.
            setCallerDisplayName(null, TelecomManager.PRESENTATION_UNKNOWN)
        }

        if (previousHasVideo != metadata.hasVideo) {
            metadata.hasVideo?.let { applyVideoState(it) }
        }
    }

    /**
     * Terminates the connection from the local side before acceptance.
     */
    fun declineCall(requestedBy: CallEndedBy = CallEndedBy.APP) {
        logger.d("Local decline for callId: $callId, requestedBy=$requestedBy")
        if (state != STATE_DISCONNECTED) endRequestedBy = requestedBy
        terminateWithCause(DisconnectCause(DisconnectCause.REMOTE))
    }

    /**
     * Terminates the active connection.
     */
    fun hungUp(requestedBy: CallEndedBy = CallEndedBy.APP) {
        logger.d("Local hang up for callId: $callId, requestedBy=$requestedBy")
        if (state != STATE_DISCONNECTED) endRequestedBy = requestedBy
        dispatcher(CallMediaEvent.AudioMuting, metadata.copy(hasMute = isMute))
        terminateWithCause(DisconnectCause(DisconnectCause.LOCAL))
    }

    /**
     * Logic triggered when the call enters an active talking state.
     */
    private fun onActiveConnection() {
        logger.i("Connection became active for callId: $callId")
        audioManager.stopRingtone()
        audioManager.stopCallWaitingTone()
        // IncomingCallService release (IC_RELEASE_HANDED_OVER) is intentionally NOT triggered
        // here from :callkeep_core. ForegroundService.handleCSReportAnswerCall() owns that
        // trigger and sets pendingReleaseCallback before firing it, ensuring performAnswerCall
        // reaches the main Flutter engine only after the background isolate confirms its
        // signaling WebSocket is closed. Triggering release from both places would race and
        // risk pendingReleaseCallback being null when the isolate acks.
        notificationManager.showActiveCallNotification(
            callId,
            metadata.copy(connectionState = CallConnectionState.ACTIVE),
        )

        if (Build.VERSION.SDK_INT == Build.VERSION_CODES.O_MR1) {
            val update = metadata.copy(hasMute = isMute)
            dispatcher(CallMediaEvent.AudioMuting, update)
        }

        // If the incoming call is answered as audio-only, we set a flag to prevent
        // the speaker from turning on automatically if the remote party adds video later.
        // This prevents blasting audio into the user's ear.
        if (!hasVideo) {
            preventAutoSpeakerEnforcement = true
        }

        enforceVideoSpeakerLogic()

        // On OEM Telecom implementations (e.g. MIUI Android 9-12) that skip audio-focus setup
        // for outgoing self-managed calls, callAudioState is never delivered and
        // AudioManager.setMode(MODE_IN_COMMUNICATION) is never called. Without that mode,
        // WebRTC's AudioRecord(VOICE_COMMUNICATION) and AudioTrack(STREAM_VOICE_CALL) cannot
        // access the voice call path on these devices — both mic capture and speaker playback
        // stall completely. Explicitly set the mode here so WebRTC audio works.
        // On AOSP, callAudioState is non-null (Telecom already set the mode), so the guard
        // keeps this change inert on standard Android.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE && callAudioState == null) {
            val sysAm = context.getSystemService(android.content.Context.AUDIO_SERVICE) as android.media.AudioManager
            if (sysAm.mode != android.media.AudioManager.MODE_IN_COMMUNICATION) {
                sysAm.mode = android.media.AudioManager.MODE_IN_COMMUNICATION
                audioModeForced = true
                logger.d("onActiveConnection: forced MODE_IN_COMMUNICATION (callAudioState null — OEM workaround)")
            }

            // Telecom normally requests call audio focus for us when a self-managed connection
            // becomes active (CallAudioModeStateMachine); the same OEM bug that skips setMode()
            // also skips this. Without it, another app's audio focus can keep suppressing
            // WebRTC's stream even after MODE_IN_COMMUNICATION is set. requestAudioFocusForCall()
            // is a hidden @SystemApi we can't call, so mirror the intent with the public API.
            if (forcedAudioFocusRequest == null) {
                val attributes =
                    AudioAttributes
                        .Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                val request =
                    AudioFocusRequest
                        .Builder(android.media.AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                        .setAudioAttributes(attributes)
                        .build()
                val result = sysAm.requestAudioFocus(request)
                if (result == android.media.AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                    forcedAudioFocusRequest = request
                    logger.d("onActiveConnection: acquired call audio focus (OEM workaround)")
                } else {
                    logger.w("onActiveConnection: audio focus request denied (result=$result)")
                }
            }
        }

        // Proactively emit audio device state for OEM Telecom implementations that do not
        // call setCallAudioState for outgoing calls (e.g. MIUI Android 12). On AOSP,
        // CallAudioRouteStateMachine.resendSystemAudioState() fires during call setup and
        // triggers onCallAudioStateChanged; on MIUI that step is skipped for outgoing calls,
        // leaving callAudioState null and audio devices undiscovered until the next routing
        // event. forceUpdateAudioState() falls back to AudioManager enumeration when null.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            forceUpdateAudioState()
        }
    }

    /**
     * Called once Telecom has taken this outgoing connection, that is after
     * [PhoneConnectionService.onCreateOutgoingConnection] returned it and the framework handed it
     * over: from here the call exists in Telecom with this connection attached. The connection
     * reached DIALING earlier, inside the factory, before Telecom had it.
     */
    internal fun onAcceptedByTelecom() {
        logger.i("Accepted by Telecom, callId: $callId state: ${Connection.stateToString(state)}")
        // The user placed this call from the app a moment ago and may leave the app while it
        // rings. The call service needs the microphone foreground type to keep recording while
        // the app is in the background, and since Android 14 that type is granted only to a
        // service started while the app is visible. Waiting for the answer is too late: the app
        // may be in the background by then, and on Android 17 it can no longer bring itself to
        // the front when the other side answers. Started now, the service keeps the type for the
        // whole call; the answer only switches its notification from "outgoing" to "active".
        if (state != STATE_DIALING) return
        notificationManager.showActiveCallNotification(
            callId,
            metadata.copy(connectionState = CallConnectionState.DIALING),
        )
    }

    /**
     * Logic triggered when the local side starts dialing.
     */
    private fun onDialing() {
        logger.d("Dialing callId: $callId")
        dispatcher(CallLifecycleEvent.OngoingCall, metadata)

        // If the outgoing call is initiated as audio-only, we prevent the speaker
        // from being forced on if the remote party answers with video or upgrades mid-call.
        if (!hasVideo) {
            preventAutoSpeakerEnforcement = true
        }

        enforceVideoSpeakerLogic()
    }

    /**
     * Updates the video provider and profile based on session requirements.
     */
    private fun applyVideoState(hasVideo: Boolean) {
        if (hasVideo) {
            videoProvider = PhoneVideoProvider()
            videoState = VideoProfile.STATE_BIDIRECTIONAL

            // Immediately enforce speaker if the user upgrades to video during an active call.
            enforceVideoSpeakerLogic()
        } else {
            videoProvider = null
            videoState = VideoProfile.STATE_AUDIO_ONLY
        }
    }

    /**
     * Executes an asynchronous endpoint switch for API 34+.
     *
     * Prevents duplicate requests and potential race conditions by tracking the
     * [pendingEndpointRequest] and ensuring only one active transition per
     * endpoint occurs at a time.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun performEndpointChange(endpoint: CallEndpoint) {
        synchronized(this) {
            if (pendingEndpointRequest?.identifier == endpoint.identifier) {
                logger.d("Skipping duplicate endpoint change request for endpoint: ${endpoint.identifier}")
                return
            }
            pendingEndpointRequest = endpoint
        }
        requestCallEndpointChange(
            endpoint,
            audioEndpointChangeExecutor,
            EndpointChangeReceiver(endpoint),
        )
    }

    /**
     * Converts a [CallEndpoint] into a domain [AudioDevice] model.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun mapEndpointToAudioDevice(endpoint: CallEndpoint) =
        AudioDevice(
            type =
                when (endpoint.endpointType) {
                    CallEndpoint.TYPE_EARPIECE -> AudioDeviceType.EARPIECE
                    CallEndpoint.TYPE_SPEAKER -> AudioDeviceType.SPEAKER
                    CallEndpoint.TYPE_BLUETOOTH -> AudioDeviceType.BLUETOOTH
                    CallEndpoint.TYPE_WIRED_HEADSET -> AudioDeviceType.WIRED_HEADSET
                    CallEndpoint.TYPE_STREAMING -> AudioDeviceType.STREAMING
                    else -> AudioDeviceType.UNKNOWN
                },
            name = endpoint.endpointName.toString(),
            id = endpoint.identifier.toString(),
        )

    /**
     * Converts a [CallAudioState] route into a domain [AudioDevice] model.
     */
    private fun mapRouteToAudioDevice(route: Int) =
        AudioDevice(
            type =
                when (route) {
                    CallAudioState.ROUTE_EARPIECE -> AudioDeviceType.EARPIECE
                    CallAudioState.ROUTE_SPEAKER -> AudioDeviceType.SPEAKER
                    CallAudioState.ROUTE_BLUETOOTH -> AudioDeviceType.BLUETOOTH
                    CallAudioState.ROUTE_WIRED_HEADSET -> AudioDeviceType.WIRED_HEADSET
                    CallAudioState.ROUTE_STREAMING -> AudioDeviceType.STREAMING
                    else -> AudioDeviceType.UNKNOWN
                },
        )

    /**
     * Parses the supported route mask into a list of [AudioDevice] models.
     */
    private fun mapSupportedRoutes(mask: Int) =
        listOfNotNull(
            if (mask and CallAudioState.ROUTE_EARPIECE != 0) AudioDevice(AudioDeviceType.EARPIECE) else null,
            if (mask and CallAudioState.ROUTE_SPEAKER != 0) AudioDevice(AudioDeviceType.SPEAKER) else null,
            if (mask and CallAudioState.ROUTE_BLUETOOTH != 0) AudioDevice(AudioDeviceType.BLUETOOTH) else null,
            if (mask and CallAudioState.ROUTE_WIRED_HEADSET != 0) AudioDevice(AudioDeviceType.WIRED_HEADSET) else null,
            if (mask and CallAudioState.ROUTE_STREAMING != 0) AudioDevice(AudioDeviceType.STREAMING) else null,
        )

    /**
     * Maps domain device types back to Telecom route integers.
     */
    private fun mapDeviceTypeToRoute(type: AudioDeviceType) =
        when (type) {
            AudioDeviceType.EARPIECE -> CallAudioState.ROUTE_EARPIECE
            AudioDeviceType.SPEAKER -> CallAudioState.ROUTE_SPEAKER
            AudioDeviceType.BLUETOOTH -> CallAudioState.ROUTE_BLUETOOTH
            AudioDeviceType.WIRED_HEADSET -> CallAudioState.ROUTE_WIRED_HEADSET
            else -> CallAudioState.ROUTE_WIRED_OR_EARPIECE
        }

    /**
     * Routes audio hardware directly via [android.media.AudioManager], bypassing Telecom.
     *
     * Required for OEM Telecom implementations (e.g. MIUI Android 12) that silently ignore
     * [Connection.setAudioRoute] for self-managed calls.
     *
     * [android.media.AudioManager.setCommunicationDevice] (API 31+) only routes audio when the
     * stack is in [android.media.AudioManager.MODE_IN_COMMUNICATION] (VoIP). On MIUI Android 12,
     * outgoing self-managed calls are misclassified as cellular (`IS_IPCALL=false` in the
     * ConnectionRequest extras), so MIUI runs audio in [android.media.AudioManager.MODE_IN_CALL]
     * instead — making [android.media.AudioManager.setCommunicationDevice] a no-op.
     *
     * [android.media.AudioManager.isSpeakerphoneOn] works in both
     * [android.media.AudioManager.MODE_IN_CALL] and
     * [android.media.AudioManager.MODE_IN_COMMUNICATION] and is used as the reliable fallback.
     */
    private fun directRouteAudioDevice(type: AudioDeviceType) {
        val sysAm = context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        val mode = sysAm.mode
        logger.d("directRouteAudioDevice: type=$type, audioMode=$mode")

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && mode == android.media.AudioManager.MODE_IN_COMMUNICATION) {
            val targetType =
                when (type) {
                    AudioDeviceType.SPEAKER -> {
                        android.media.AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                    }

                    AudioDeviceType.EARPIECE -> {
                        android.media.AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                    }

                    AudioDeviceType.BLUETOOTH -> {
                        android.media.AudioDeviceInfo.TYPE_BLUETOOTH_SCO
                    }

                    AudioDeviceType.WIRED_HEADSET -> {
                        android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET
                    }

                    else -> {
                        logger.w("directRouteAudioDevice: unsupported type=$type, skipping")
                        return
                    }
                }
            val deviceInfo = sysAm.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type == targetType }
            if (deviceInfo != null && sysAm.setCommunicationDevice(deviceInfo)) {
                logger.d("directRouteAudioDevice: setCommunicationDevice succeeded for type=$type")
                return
            }
            logger.w("directRouteAudioDevice: setCommunicationDevice failed for type=$type, falling back")
        }

        // setSpeakerphoneOn works in both MODE_IN_CALL and MODE_IN_COMMUNICATION.
        // It is deprecated since API 31 but remains the correct fallback when MIUI
        // misclassifies the outgoing self-managed call as cellular (MODE_IN_CALL).
        @Suppress("DEPRECATION")
        sysAm.isSpeakerphoneOn = (type == AudioDeviceType.SPEAKER)
        logger.d("directRouteAudioDevice: setSpeakerphoneOn=${type == AudioDeviceType.SPEAKER}")
    }

    /**
     * Locates the best matching endpoint for a requested speaker state.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun findSpeakerEndpoint(isActive: Boolean): CallEndpoint? {
        if (isActive) {
            return availableCallEndpoints.firstOrNull { it.endpointType == CallEndpoint.TYPE_SPEAKER }
        }

        // Fallback priority: Bluetooth -> Wired -> Streaming -> Earpiece
        return availableCallEndpoints.firstOrNull { it.endpointType == CallEndpoint.TYPE_BLUETOOTH }
            ?: availableCallEndpoints.firstOrNull { it.endpointType == CallEndpoint.TYPE_WIRED_HEADSET }
            ?: availableCallEndpoints.firstOrNull { it.endpointType == CallEndpoint.TYPE_STREAMING }
            ?: availableCallEndpoints.firstOrNull { it.endpointType == CallEndpoint.TYPE_EARPIECE }
    }

    /**
     * Logic to determine the correct audio route on legacy devices.
     */
    private fun determineLegacyRoute(isActive: Boolean): Int {
        if (isActive) return CallAudioState.ROUTE_SPEAKER

        // Fallback priority: Bluetooth -> Wired -> Earpiece
        return when {
            audioManager.isBluetoothConnected() -> CallAudioState.ROUTE_BLUETOOTH
            audioManager.isWiredHeadsetConnected() -> CallAudioState.ROUTE_WIRED_HEADSET
            else -> CallAudioState.ROUTE_EARPIECE
        }
    }

    /**
     * Maps a [DisconnectCause] to the corresponding [CallLifecycleEvent] broadcast event.
     *
     * [DisconnectCause.REMOTE] maps to [CallLifecycleEvent.DeclineCall].
     * All other causes (local hang-up, rejection, timeout, etc.) map to [CallLifecycleEvent.HungUp].
     */
    private fun eventForDisconnectCause(cause: DisconnectCause?): CallLifecycleEvent =
        if (cause?.code == DisconnectCause.REMOTE) {
            CallLifecycleEvent.DeclineCall
        } else {
            CallLifecycleEvent.HungUp
        }

    /**
     * Who ended the call, for the event [onDisconnect] dispatches.
     *
     * A request made through [hungUp] or [declineCall] names its initiator. Without one, the
     * cause tells: Telecom's [onReject] (the system call UI) is the user; [DisconnectCause.CANCELED]
     * is the ring timeout of [onTimeoutTriggered]; no cause at all is Telecom calling [onDisconnect]
     * itself, which it does for a hang-up from a headset, a Bluetooth device or the system UI - the
     * user. Telecom gives no cause either when it tears a self-managed call down on its own (another
     * call preempting it), which reads as the user too: the platform does not tell the two apart.
     * Anything else is the platform's. A [DisconnectCause.REMOTE] always comes with a request
     * ([declineCall]).
     */
    private fun endedByFor(
        requested: CallEndedBy?,
        cause: DisconnectCause?,
    ): CallEndedBy =
        requested ?: when (cause?.code) {
            null -> CallEndedBy.USER
            DisconnectCause.REJECTED -> CallEndedBy.USER
            DisconnectCause.CANCELED -> CallEndedBy.SYSTEM
            else -> CallEndedBy.SYSTEM
        }

    /**
     * Terminates the connection with the given [disconnectCause].
     *
     * Uses [state] as the guard: if the connection is not yet [STATE_DISCONNECTED], runs
     * the full cleanup via [setDisconnected] and [onDisconnect]. If already disconnected,
     * skips cleanup and re-dispatches the broadcast using the stored [disconnectCause] so
     * late-arriving consumers (e.g. a one-shot endCall confirmation receiver) still receive
     * teardown confirmation without waiting for a timeout.
     *
     * All broadcast consumers are expected to be idempotent.
     *
     * @param disconnectCause The reason for disconnection.
     */
    fun terminateWithCause(disconnectCause: DisconnectCause) {
        if (state != STATE_DISCONNECTED) {
            setDisconnected(disconnectCause)
            onDisconnect()
        } else {
            logger.v("terminateWithCause: already disconnected for callId: $callId, re-dispatching stored cause")
            dispatcher(eventForDisconnectCause(this.disconnectCause), metadata.copy(endedBy = endedBy))
        }
    }

    /**
     * Implementation of [OutcomeReceiver] for monitoring endpoint switches.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private inner class EndpointChangeReceiver(
        private val endpoint: CallEndpoint,
    ) : OutcomeReceiver<Void, CallEndpointException> {
        override fun onResult(p0: Void?) {
            logger.d("Endpoint successfully changed to: $endpoint")
            synchronized(this@PhoneConnection) {
                if (pendingEndpointRequest?.identifier == endpoint.identifier) {
                    pendingEndpointRequest = null
                }
            }
        }

        override fun onError(error: CallEndpointException) {
            logger.e("Endpoint change failed for $endpoint: ${error.message}")
            synchronized(this@PhoneConnection) {
                if (pendingEndpointRequest?.identifier == endpoint.identifier) {
                    pendingEndpointRequest = null
                }
            }
        }
    }

    companion object {
        private const val TAG = "PhoneConnection"
        private val logger = Log(TAG)

        /**
         * Shared single-thread executor for handling endpoint changes efficiently across all connections.
         * Using a shared executor prevents resource exhaustion and ensures sequential execution.
         */
        private val audioEndpointChangeExecutor = Executors.newSingleThreadExecutor()

        /**
         * Factory method for incoming call instances.
         */
        internal fun createIncomingPhoneConnection(
            context: Context,
            dispatcher: PerformDispatchHandle,
            metadata: CallMetadata,
            onDisconnect: (connection: PhoneConnection) -> Unit,
            callGroup: TelecomCallGroup,
        ) = PhoneConnection(
            context = context,
            dispatcher = dispatcher,
            metadata = metadata,
            onDisconnectCallback = onDisconnect,
            callGroup = callGroup,
            timeout = ConnectionTimeout.createIncomingConnectionTimeout(context),
        ).apply {
            setInitialized()
            setRinging()
        }

        /**
         * Factory method for outgoing call instances.
         */
        internal fun createOutgoingPhoneConnection(
            context: Context,
            dispatcher: PerformDispatchHandle,
            metadata: CallMetadata,
            onDisconnect: (connection: PhoneConnection) -> Unit,
            callGroup: TelecomCallGroup,
        ) = PhoneConnection(
            context = context,
            dispatcher = dispatcher,
            metadata = metadata,
            onDisconnectCallback = onDisconnect,
            callGroup = callGroup,
            timeout = ConnectionTimeout.createOutgoingConnectionTimeout(context),
        ).apply {
            val name = metadata.name
            if (name != null) {
                setCallerDisplayName(name, TelecomManager.PRESENTATION_ALLOWED)
            } else {
                setCallerDisplayName(null, TelecomManager.PRESENTATION_UNKNOWN)
            }
            setInitialized()
            setDialing()
        }
    }
}

/**
 * Handles automated disconnection for calls that remain in transient states too long.
 */
class ConnectionTimeout(
    val timeoutDurationMs: Long,
    val states: List<Int>,
) {
    private val handler = Handler(Looper.getMainLooper())
    private var timeoutRunnable: Runnable? = null

    /**
     * Starts the countdown timer for the current state.
     */
    fun start(timeoutCallback: () -> Unit) {
        cancel()
        val runnable = Runnable(timeoutCallback)
        timeoutRunnable = runnable
        handler.postDelayed(runnable, timeoutDurationMs)
    }

    /**
     * Stops and clears any pending timeout timers.
     */
    fun cancel() {
        timeoutRunnable?.let(handler::removeCallbacks)
        timeoutRunnable = null
    }

    companion object {
        /**
         * Telecom states that trigger the timeout for incoming calls.
         */
        private val DEFAULT_INCOMING_STATES = listOf(Connection.STATE_NEW, Connection.STATE_RINGING)

        /**
         * Telecom states that trigger the timeout for outgoing calls.
         */
        private val DEFAULT_OUTGOING_STATES = listOf(Connection.STATE_DIALING)

        /**
         * Creates a timeout configuration for outgoing dialing.
         * The duration is read from [StorageDelegate.Timeout] so it can be configured via [CallkeepAndroidOptions].
         */
        fun createOutgoingConnectionTimeout(context: Context) = ConnectionTimeout(StorageDelegate.Timeout.getOutgoingCallTimeoutMs(context), DEFAULT_OUTGOING_STATES)

        /**
         * Creates a timeout configuration for incoming ringing.
         * The duration is read from [StorageDelegate.Timeout] so it can be configured via [CallkeepAndroidOptions].
         */
        fun createIncomingConnectionTimeout(context: Context) = ConnectionTimeout(StorageDelegate.Timeout.getIncomingCallTimeoutMs(context), DEFAULT_INCOMING_STATES)
    }
}

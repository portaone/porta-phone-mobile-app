package com.webtrit.callkeep.services.core

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.annotation.ChecksSdkIntAtLeast
import androidx.annotation.RequiresPermission
import com.webtrit.callkeep.PIncomingCallError
import com.webtrit.callkeep.common.TelephonyUtils
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.broadcaster.CallCommandEvent
import com.webtrit.callkeep.services.services.connection.PhoneConnectionService
import com.webtrit.callkeep.services.services.connection.ServiceAction
import com.webtrit.callkeep.services.services.connection.StandaloneCallService
import com.webtrit.callkeep.services.services.connection.StandaloneServiceAction

/**
 * Single routing point between the Telecom-backed and standalone call management backends.
 *
 * On devices that can host our calls in Telecom, commands are forwarded to
 * [PhoneConnectionService], which integrates with the Android Telecom framework.
 * On devices that cannot (e.g. some tablets, Android Go builds, certain OEM configs,
 * and every release below API 26, where a self-managed PhoneAccount does not exist),
 * commands are forwarded to [StandaloneCallService], which manages calls independently
 * via [android.media.AudioManager].
 *
 * All callers (primarily [InProcessCallkeepCore]) go through this router and have no
 * knowledge of which backend is active. Neither backend service needs routing logic —
 * each is a pure implementation of its own call management strategy.
 */
class CallServiceRouter(
    context: Context,
) {
    /** True when Telecom can host our calls on this device and release. Immutable after construction. */
    @ChecksSdkIntAtLeast(api = Build.VERSION_CODES.O)
    val isTelecomSupported: Boolean = TelephonyUtils.isTelecomSupported(context)

    private val ctx: Context = context.applicationContext

    // -------------------------------------------------------------------------
    // Call lifecycle
    // -------------------------------------------------------------------------

    fun startIncomingCall(
        metadata: CallMetadata,
        onSuccess: () -> Unit,
        onError: (PIncomingCallError?) -> Unit,
    ) = route(
        telecom = { PhoneConnectionService.startIncomingCall(ctx, metadata, onSuccess, onError) },
        standalone = { StandaloneCallService.startIncomingCall(ctx, metadata, onSuccess, onError) },
    )

    @RequiresPermission(Manifest.permission.CALL_PHONE)
    fun startOutgoingCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startOutgoingCall(ctx, metadata) },
            standalone = { StandaloneCallService.startOutgoingCall(ctx, metadata) },
        )

    fun startAnswerCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startAnswerCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.AnswerCall, metadata) },
        )

    fun startDeclineCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startDeclineCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.DeclineCall, metadata) },
        )

    /** Permanently withdraws an incoming UUID that was rejected before app presentation. */
    fun cancelIncomingCall(callId: String) =
        route(
            telecom = { PhoneConnectionService.cancelIncomingCall(ctx, callId) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.CancelIncomingCall, CallMetadata(callId = callId)) },
        )

    fun startHungUpCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startHungUpCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.HungUpCall, metadata) },
        )

    fun startEstablishCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startEstablishCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.EstablishCall, metadata) },
        )

    fun startUpdateCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startUpdateCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.UpdateCall, metadata) },
        )

    fun startSendDtmfCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startSendDtmfCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.SendDtmf, metadata) },
        )

    fun startMutingCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startMutingCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.Muting, metadata) },
        )

    fun startHoldingCall(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startHoldingCall(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.Holding, metadata) },
        )

    fun startSpeaker(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.startSpeaker(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.Speaker, metadata) },
        )

    fun setAudioDevice(metadata: CallMetadata) =
        route(
            telecom = { PhoneConnectionService.setAudioDevice(ctx, metadata) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.AudioDeviceSet, metadata) },
        )

    // -------------------------------------------------------------------------
    // Service lifecycle
    // -------------------------------------------------------------------------

    fun tearDownService() =
        route(
            telecom = { PhoneConnectionService.tearDown(ctx) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.CleanConnections, null) },
        )

    fun sendTearDownConnections() =
        route(
            telecom = { PhoneConnectionService.sendTearDownConnections(ctx) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.TearDownConnections, null) },
        )

    /**
     * Asks the backend, ahead of the outgoing call [startingCallId], to hang up the connections
     * the app does not hold; the reply is [CallCommandEvent.StrayConnectionsReleased]. The
     * standalone backend lives in this process and has no connection the app cannot see, so
     * there the reply is given at once.
     */
    fun releaseStrayConnections(
        keepCallIds: List<String>,
        startingCallId: String,
    ) = route(
        telecom = { PhoneConnectionService.sendReleaseStrayConnections(ctx, keepCallIds, startingCallId) },
        standalone = { CallkeepCore.instance.notifyConnectionEvent(CallCommandEvent.StrayConnectionsReleased) },
    )

    fun sendReserveAnswer(callId: String) =
        route(
            telecom = { PhoneConnectionService.sendReserveAnswer(ctx, callId) },
            standalone = {
                StandaloneCallService.communicate(
                    ctx,
                    StandaloneServiceAction.ReserveAnswer,
                    CallMetadata(callId = callId),
                )
            },
        )

    fun sendCleanConnections() =
        route(
            telecom = { PhoneConnectionService.sendCleanConnections(ctx) },
            standalone = { StandaloneCallService.communicate(ctx, StandaloneServiceAction.CleanConnections, null) },
        )

    fun replayAudioState() =
        route(
            telecom = { PhoneConnectionService.replayAudioState(ctx) },
            standalone = {
                if (StandaloneCallService.isRunning) {
                    StandaloneCallService.communicate(ctx, StandaloneServiceAction.ReplayAudioState, null)
                }
            },
        )

    fun replayConnectionStates() =
        route(
            telecom = { PhoneConnectionService.replayConnectionStates(ctx) },
            standalone = {
                if (StandaloneCallService.isRunning) {
                    StandaloneCallService.communicate(ctx, StandaloneServiceAction.ReplayConnectionStates, null)
                }
            },
        )

    // -------------------------------------------------------------------------
    // Call grouping
    // -------------------------------------------------------------------------

    /**
     * Asks the active backend to present [callIds] as one group, returning whether it can group
     * calls at all.
     *
     * Unlike every other command here the answer matters to the caller, because grouping is the
     * one thing the two backends do not both do yet. A backend that cannot group says so by
     * refusing.
     */
    fun setCallGroup(callIds: List<String>): Boolean =
        route(
            telecom = {
                PhoneConnectionService.startCallGroup(ctx, ServiceAction.SetCallGroup, callIds)
                true
            },
            standalone = {
                StandaloneCallService.sendCallGroup(ctx, StandaloneServiceAction.SetCallGroup, callIds)
                true
            },
        )

    /** Counterpart of [setCallGroup]. */
    fun unsetCallGroup(callIds: List<String>): Boolean =
        route(
            telecom = {
                PhoneConnectionService.startCallGroup(ctx, ServiceAction.UnsetCallGroup, callIds)
                true
            },
            standalone = {
                StandaloneCallService.sendCallGroup(ctx, StandaloneServiceAction.UnsetCallGroup, callIds)
                true
            },
        )

    // -------------------------------------------------------------------------
    // Internal
    // -------------------------------------------------------------------------

    private inline fun <T> route(
        telecom: () -> T,
        standalone: () -> T,
    ): T = if (isTelecomSupported) telecom() else standalone()
}

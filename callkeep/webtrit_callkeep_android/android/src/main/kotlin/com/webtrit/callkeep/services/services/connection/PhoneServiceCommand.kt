package com.webtrit.callkeep.services.services.connection

import android.content.Intent
import com.webtrit.callkeep.common.CallDataConst
import com.webtrit.callkeep.models.CallMetadata

/**
 * Typed representation of a command delivered to [PhoneConnectionService.onStartCommand].
 *
 * Parsing the [Intent] (action lookup + [CallMetadata] extraction) is performed once in [from]
 * instead of eagerly at the top of `onStartCommand`. This removes the crash where
 * `CallMetadata.fromBundle` was invoked on the bare intent extras BEFORE the surrounding
 * try/catch: Binder IPC can deliver a non-null but empty [android.os.Bundle] for the no-extras
 * lifecycle commands ([ServiceAction.TearDownConnections], [ServiceAction.CleanConnections],
 * [ServiceAction.ReplayAudioState], [ServiceAction.ReplayConnectionStates]), and the missing-`callId`
 * `IllegalArgumentException` then propagated uncaught out of `onStartCommand`.
 *
 * With this factory each command type owns exactly the data it needs:
 *  - lifecycle commands carry nothing and never touch the extras;
 *  - [Reserve] carries a non-null `callId`;
 *  - [CallOp] carries the raw [ServiceAction] plus nullable metadata for the dispatcher path.
 */
sealed class PhoneServiceCommand {
    data object TearDown : PhoneServiceCommand()

    data object Clean : PhoneServiceCommand()

    data object ReplayAudio : PhoneServiceCommand()

    data object ReplayConnections : PhoneServiceCommand()

    data class Reserve(
        val callId: String,
    ) : PhoneServiceCommand()

    data class CancelIncoming(
        val callId: String,
    ) : PhoneServiceCommand()

    data class ReleaseStrays(
        val keepCallIds: List<String>,
        val startingCallId: String?,
    ) : PhoneServiceCommand()

    data class CallOp(
        val action: ServiceAction,
        val metadata: CallMetadata?,
    ) : PhoneServiceCommand()

    data class Group(
        val action: ServiceAction,
        val callIds: List<String>,
    ) : PhoneServiceCommand()

    companion object {
        /**
         * Builds a [PhoneServiceCommand] from [intent], or returns `null` when the action is
         * unknown/missing or a command that requires a `callId`/metadata is missing it. A `null`
         * result is non-fatal: the caller logs and ignores the intent.
         */
        fun from(intent: Intent): PhoneServiceCommand? {
            val action = ServiceAction.from(intent.action) ?: return null
            return when (action) {
                ServiceAction.TearDownConnections -> {
                    TearDown
                }

                ServiceAction.CleanConnections -> {
                    Clean
                }

                ServiceAction.ReplayAudioState -> {
                    ReplayAudio
                }

                ServiceAction.ReplayConnectionStates -> {
                    ReplayConnections
                }

                ServiceAction.ReserveAnswer -> {
                    intent.extras?.getString(CallDataConst.CALL_ID)?.let { Reserve(it) }
                }

                ServiceAction.CancelIncomingCall -> {
                    intent.extras?.getString(CallDataConst.CALL_ID)?.let { CancelIncoming(it) }
                }

                ServiceAction.ReleaseStrayConnections -> {
                    // The calls to keep. None at all is the usual case - the app holds no call
                    // when it starts one - so a missing or empty list parses.
                    ReleaseStrays(
                        keepCallIds = intent.extras?.getStringArray(CallDataConst.CALL_IDS)?.toList() ?: emptyList(),
                        startingCallId = intent.extras?.getString(CallDataConst.CALL_ID),
                    )
                }

                ServiceAction.SetCallGroup,
                ServiceAction.UnsetCallGroup,
                -> {
                    // Membership belongs to the group, not to any call in it, so this carries a
                    // plain list of ids rather than CallMetadata. An empty one parses: it is a
                    // request that changes nothing, not a malformed intent.
                    intent.extras?.getStringArray(CallDataConst.CALL_IDS)?.let { Group(action, it.toList()) }
                }

                else -> {
                    CallOp(action, intent.extras?.let { CallMetadata.fromBundleOrNull(it) })
                }
            }
        }
    }
}

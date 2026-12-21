package com.webtrit.callkeep.notifications

import android.content.Context
import androidx.annotation.StringRes
import com.webtrit.callkeep.PNotificationTexts
import com.webtrit.callkeep.R
import com.webtrit.callkeep.common.StorageDelegate

/**
 * A text of the call notifications.
 *
 * Android picks string resources by the phone's system language, while the app lets a person
 * choose another language for itself, and the plugin carries no translations of its own. The app
 * therefore hands over the texts in the language it shows ([PNotificationTexts]); they are stored
 * and read here. A text the app has not given yet falls back to the plugin's English resource
 * [fallback]. The names of the notification channels are not texts of this kind: they stay the
 * plugin's resources.
 */
enum class NotificationText(
    @StringRes private val fallback: Int,
) {
    INCOMING_CALL_TITLE(R.string.incoming_call_title),
    INCOMING_CALL_DESCRIPTION(R.string.incoming_call_description),
    INCOMING_VIDEO_CALL_TITLE(R.string.incoming_video_call_title),
    INCOMING_VIDEO_CALL_DESCRIPTION(R.string.incoming_video_call_description),
    ANSWER_BUTTON(R.string.answer_call_button_text),
    DECLINE_BUTTON(R.string.decline_button_text),
    HANG_UP_BUTTON(R.string.hang_up_button_text),
    UNKNOWN_CALLER(R.string.unknown_caller),
    OUTGOING_CALL_TITLE(R.string.push_notification_outgoing_call_title),
    ACTIVE_CALL_TITLE(R.string.push_notification_active_call_channel_title),
    ACTIVE_CALLS_TITLE(R.string.push_notification_active_calls_channel_title),
    QUEUED_CALL_TITLE(R.string.queued_call_title),
    QUEUED_CALL_DESCRIPTION(R.string.queued_call_description),
    DECLINE_RINGING_BUTTON(R.string.queued_call_decline_ringing_button_text),
    SCREEN_SHARE_TITLE(R.string.screen_share_notification_title),
    SCREEN_SHARE_DESCRIPTION(R.string.screen_share_notification_text),
    SCREEN_SHARE_STOP_BUTTON(R.string.screen_share_stop_button_text),
    ;

    /** The text the app gave, or the English resource before it gave one. */
    fun get(context: Context): String = StorageDelegate.NotificationTexts.get(context, name) ?: context.getString(fallback)

    /**
     * A description with [callerName] in it. The app's text marks the place with
     * [CALLER_NAME_PLACEHOLDER]; it is replaced as plain text, so a `%` a translation may carry is
     * never read as a format.
     */
    fun get(
        context: Context,
        callerName: String,
    ): String =
        StorageDelegate.NotificationTexts.get(context, name)?.replace(CALLER_NAME_PLACEHOLDER, callerName)
            ?: context.getString(fallback, callerName)

    companion object {
        const val CALLER_NAME_PLACEHOLDER = "{callerName}"

        /** Stores [texts]; the app gives every text each time, so they replace the ones given before. */
        fun save(
            context: Context,
            texts: PNotificationTexts,
        ) {
            StorageDelegate.NotificationTexts.save(
                context,
                mapOf(
                    INCOMING_CALL_TITLE to texts.incomingCallTitle,
                    INCOMING_CALL_DESCRIPTION to texts.incomingCallDescription,
                    INCOMING_VIDEO_CALL_TITLE to texts.incomingVideoCallTitle,
                    INCOMING_VIDEO_CALL_DESCRIPTION to texts.incomingVideoCallDescription,
                    ANSWER_BUTTON to texts.answerButton,
                    DECLINE_BUTTON to texts.declineButton,
                    HANG_UP_BUTTON to texts.hangUpButton,
                    UNKNOWN_CALLER to texts.unknownCaller,
                    OUTGOING_CALL_TITLE to texts.outgoingCallTitle,
                    ACTIVE_CALL_TITLE to texts.activeCallTitle,
                    ACTIVE_CALLS_TITLE to texts.activeCallsTitle,
                    QUEUED_CALL_TITLE to texts.queuedCallTitle,
                    QUEUED_CALL_DESCRIPTION to texts.queuedCallDescription,
                    DECLINE_RINGING_BUTTON to texts.declineRingingButton,
                    SCREEN_SHARE_TITLE to texts.screenShareTitle,
                    SCREEN_SHARE_DESCRIPTION to texts.screenShareDescription,
                    SCREEN_SHARE_STOP_BUTTON to texts.screenShareStopButton,
                ).mapKeys { it.key.name },
            )
        }
    }
}

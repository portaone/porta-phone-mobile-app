package com.webtrit.callkeep

import android.content.Context
import com.webtrit.callkeep.notifications.NotificationText

/** Takes the texts of the call notifications from the app; see [NotificationText]. */
class NotificationTextsApi(
    private val context: Context,
) : PHostNotificationTextsApi {
    override fun setNotificationTexts(texts: PNotificationTexts) {
        NotificationText.save(context, texts)
    }
}

package com.webtrit.callkeep.managers

import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/**
 * Wear OS has no full-screen intent and puts a notification up as a call card only when it is
 * noisy. On a watch the incoming call goes to a channel of its own whose sound plays nothing, so
 * the card shows and the app still rings itself; a phone keeps the silent channel.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class IncomingCallWatchChannelTest {
    private val context get() = ApplicationProvider.getApplicationContext<Context>()
    private val manager get() = NotificationManagerCompat.from(context)

    private fun watch(value: Boolean) = shadowOf(context.packageManager).setSystemFeature(PackageManager.FEATURE_WATCH, value)

    @Test
    fun `a watch gets the card channel with a silent sound and no vibration`() {
        watch(true)

        NotificationChannelManager.registerNotificationChannels(context)

        assertTrue(NotificationChannelManager.usesWatchCallCard(context))
        assertEquals(
            NotificationChannelManager.INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID,
            NotificationChannelManager.incomingCallChannelId(context),
        )
        val channel = manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID)
        assertNotNull(channel)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channel!!.importance)
        assertEquals("android.resource://${context.packageName}/raw/callkeep_watch_card_silence", channel.sound.toString())
        assertFalse(channel.shouldVibrate())
        assertNull(manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID))
    }

    @Test
    fun `the silent sound of the watch channel ships under the name the channel keeps`() {
        // Channels already on watches point at this name; renaming or dropping the file would
        // leave them pointing at nothing.
        assertTrue(context.resources.getIdentifier("callkeep_watch_card_silence", "raw", context.packageName) != 0)
    }

    @Test
    fun `a phone keeps the silent incoming-call channel`() {
        watch(false)

        NotificationChannelManager.registerNotificationChannels(context)

        assertFalse(NotificationChannelManager.usesWatchCallCard(context))
        assertEquals(
            NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID,
            NotificationChannelManager.incomingCallChannelId(context),
        )
        val incoming = manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID)!!
        assertNull(incoming.sound)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, incoming.importance)
        assertEquals(
            NotificationManager.IMPORTANCE_LOW,
            manager.getNotificationChannel(NotificationChannelManager.ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID)?.importance,
        )
        assertNull(manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID))
    }

    @Test
    fun `a watch upgraded from a build with the phone channel keeps one incoming channel`() {
        watch(false)
        NotificationChannelManager.registerNotificationChannels(context)
        watch(true)

        NotificationChannelManager.registerNotificationChannels(context)

        assertNull(manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID))
        assertNotNull(manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID))
    }

    @Test
    @Config(sdk = [Build.VERSION_CODES.N])
    fun `a watch without channels keeps the phone path`() {
        watch(true)

        assertFalse(NotificationChannelManager.usesWatchCallCard(context))
        assertEquals(
            NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID,
            NotificationChannelManager.incomingCallChannelId(context),
        )
    }

    @Test
    fun `a watch notification is not insistent, a phone one is`() {
        watch(true)
        assertEquals(0, NotificationChannelManager.ringingFlags(context))

        watch(false)
        assertEquals(android.app.Notification.FLAG_INSISTENT, NotificationChannelManager.ringingFlags(context))
    }

    @Test
    fun `a watch whose incoming channel was turned off keeps the new one off`() {
        manager.createNotificationChannel(
            android.app.NotificationChannel(
                NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID,
                "Incoming calls",
                NotificationManager.IMPORTANCE_NONE,
            ),
        )
        watch(true)

        NotificationChannelManager.registerNotificationChannels(context)

        assertEquals(
            NotificationManager.IMPORTANCE_NONE,
            manager.getNotificationChannel(NotificationChannelManager.INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID)!!.importance,
        )
    }
}

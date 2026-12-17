package com.webtrit.callkeep.managers

import android.app.Notification
import android.content.Context
import android.os.Build
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * The two-argument [Notification.Builder] constructor and the [android.app.NotificationChannel]
 * class both arrived in API 26, and this plugin used each of them unguarded. Below that they are
 * a NoSuchMethodError on every notification and a NoClassDefFoundError in Service.onCreate - an
 * incoming call that never appears.
 *
 * The sandbox boots at the module's minSdkVersion or above, so the pre-O test runs on a real
 * API 24 android-all jar through a per-test [Config]: the branch under test reads the platform
 * it is actually on, and the pre-O calls it makes are the ones that platform has.
 *
 * That covers the builder and nothing else. The guard added to channel registration is not
 * testable here at all: Robolectric cannot make an API 26 class missing, and below O the compat
 * wrapper declines to register whether the guard is there or not - so a test would pass either
 * way and say nothing. Its value shows on a device, where constructing the channel is the crash.
 * What the channels are registered with is checked in [IncomingCallWatchChannelTest].
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class NotificationChannelManagerBuilderTest {
    private lateinit var context: Context

    @Before
    fun setUp() {
        context = RuntimeEnvironment.getApplication()
    }

    @Test
    fun `binds the channel from API 26 on`() {
        val notification =
            NotificationChannelManager
                .notificationBuilder(context, NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID)
                .build()

        assertEquals(NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID, notification.channelId)
    }

    @Test
    @Config(sdk = [Build.VERSION_CODES.N])
    fun `builds on API 24, where the channel constructor does not exist`() {
        val incoming =
            NotificationChannelManager
                .notificationBuilder(context, NotificationChannelManager.INCOMING_CALL_NOTIFICATION_CHANNEL_ID)
                .build()

        assertEquals(Notification.PRIORITY_HIGH, incoming.priority)
        // The channel is registered without a tone so the app can ring its own; with no channel
        // to read, the same has to be said on the notification, defaults included. This pins
        // intent rather than proving the fix: pre-O sound is absent until asked for, so it fails
        // the day someone gives this path a tone.
        assertNull(incoming.sound)
        assertEquals(0, incoming.defaults)

        val ongoing =
            NotificationChannelManager
                .notificationBuilder(context, NotificationChannelManager.ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID)
                .build()

        assertEquals(Notification.PRIORITY_LOW, ongoing.priority)
    }
}

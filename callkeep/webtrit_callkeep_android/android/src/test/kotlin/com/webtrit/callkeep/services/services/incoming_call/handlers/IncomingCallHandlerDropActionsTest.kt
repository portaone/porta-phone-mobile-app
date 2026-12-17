package com.webtrit.callkeep.services.services.incoming_call.handlers

import android.app.Notification
import android.app.Service
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.notifications.IncomingCallNotificationBuilder
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentMatchers.any
import org.mockito.ArgumentMatchers.anyInt
import org.mockito.ArgumentMatchers.eq
import org.mockito.Mockito.clearInvocations
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.verify
import org.mockito.Mockito.verifyNoInteractions
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The answer button is taken away as soon as the call is answered, and the answer can be
 * observed before this service instance has shown a notification of its own - the service may
 * have been killed after the call started ringing and recreated by the button's intent.
 *
 * In that state there is no call to describe and no notification id to reuse, so the request
 * has to be ignored. Everything the transition touches would otherwise throw.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class IncomingCallHandlerDropActionsTest {
    private val service = mock(Service::class.java)
    private val notificationBuilder = mock(IncomingCallNotificationBuilder::class.java)
    private val isolateInitializer = mock(IsolateInitializer::class.java)
    private val notifier = mock(NotificationManagerCompat::class.java)

    private val handler = IncomingCallHandler(service, notificationBuilder, isolateInitializer, notifier)

    @Test
    fun `every transition before a call was shown is ignored`() {
        handler.dropIncomingCallActions()
        handler.releaseIncomingCallNotification()
        handler.returnToForegroundSilently()

        verifyNoInteractions(service)
        verifyNoInteractions(notificationBuilder)
    }

    @Test
    fun `releasing the notification or dropping the actions after it was shown updates it in place`() {
        `when`(notificationBuilder.build()).thenReturn(mock(Notification::class.java))
        `when`(notificationBuilder.buildSilent()).thenReturn(mock(Notification::class.java))
        handler.handle(CallMetadata(callId = "call-1", displayName = "Caller"))
        val notificationId = IncomingCallNotificationBuilder.notificationId("call-1")

        // Both the release and the answer funnel into the same in-place update. It must never
        // touch the service's foreground state or cancel the notification: detaching and
        // re-promoting it (stopForeground(DETACH) + cancel + startForeground) left a CallStyle
        // notification standing without a foreground service, which Android 14+ rejects and the
        // process is killed.
        listOf(handler::releaseIncomingCallNotification, handler::dropIncomingCallActions).forEach { transition ->
            // Ignore the ringing startForeground and post done while showing the call, and the
            // previous transition; only this one matters.
            clearInvocations(service, notifier)

            transition()

            verify(notifier).notify(eq(notificationId), any(Notification::class.java))
            verify(notifier, never()).cancel(anyInt())
            verify(service, never()).stopForeground(anyInt())
            verify(service, never()).startForeground(anyInt(), any(Notification::class.java))
            verify(service, never()).startForeground(anyInt(), any(Notification::class.java), anyInt())
        }
    }

    @Test
    fun `a service that left the foreground enters it again with the silent notification`() {
        `when`(notificationBuilder.build()).thenReturn(mock(Notification::class.java))
        val silent = mock(Notification::class.java)
        `when`(notificationBuilder.buildSilent()).thenReturn(silent)

        handler.handle(CallMetadata(callId = "call-1", displayName = "Caller"))
        handler.detachForegroundNotification()
        clearInvocations(service)

        handler.returnToForegroundSilently()

        // Another launch arrived through startForegroundService; without this the process is
        // killed when the service stops (ForegroundServiceDidNotStartInTimeException).
        val notificationId = IncomingCallNotificationBuilder.notificationId("call-1")
        verify(service).startForeground(eq(notificationId), eq(silent), anyInt())
    }
}

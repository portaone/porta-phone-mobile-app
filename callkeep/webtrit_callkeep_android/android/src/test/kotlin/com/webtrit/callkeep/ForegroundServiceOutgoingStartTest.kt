package com.webtrit.callkeep

import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Build
import android.telecom.TelecomManager
import androidx.test.core.app.ApplicationProvider
import com.webtrit.callkeep.common.CallDataConst
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.models.CallHandle
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.models.FailureMetadata
import com.webtrit.callkeep.services.broadcaster.CallCommandEvent
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.core.CallkeepCore
import com.webtrit.callkeep.services.services.connection.ServiceAction
import com.webtrit.callkeep.services.services.foreground.ForegroundService
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.Duration

/**
 * The start of an outgoing call, up to the answer the Dart side waits for.
 *
 * Two things went wrong here in the field, and both ended as "the platform did not answer in
 * time" with the person told to restart the phone. A connection the app no longer held made
 * Telecom ask the person a question of its own instead of starting the call. And a refusal
 * Telecom handed over without the call's id was not recognised as the answer to that call.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class ForegroundServiceOutgoingStartTest {
    private lateinit var app: Application
    private lateinit var service: ForegroundService

    @Before
    fun prepare() {
        app = ApplicationProvider.getApplicationContext()
        ContextHolder.init(app)
        service = Robolectric.buildService(ForegroundService::class.java).create().get()
    }

    @After
    fun tearDown() {
        CallkeepCore.instance.clear()
    }

    private fun kotlinx.coroutines.CoroutineScope.start(callId: String): Deferred<PCallRequestError?> =
        async(Dispatchers.Unconfined) {
            service.startCall(callId, PHandle(PHandleTypeEnum.NUMBER, "1002"), null, false, true)
        }

    private fun idle() = shadowOf(service.mainLooper).idle()

    /** The commands the main process sent to the backend, oldest first. */
    private fun commands(): List<Intent> = generateSequence { shadowOf(app).nextStartedService }.toList()

    private fun placedWithTelecom(): Int {
        val telecom = app.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        return shadowOf(telecom).allOutgoingCalls.size
    }

    private fun released() = CallkeepCore.instance.notifyConnectionEvent(CallCommandEvent.StrayConnectionsReleased)

    @Test
    fun `the backend is asked to hang up what the app does not hold before Telecom hears of the call`() =
        runBlocking {
            val suspended = start("c1")
            idle()

            val release = commands().single { it.action == ServiceAction.ReleaseStrayConnections.action }
            assertTrue("the app holds no call yet, so none is named", release.getStringArrayExtra(CallDataConst.CALL_IDS)!!.isEmpty())
            assertEquals("c1", release.getStringExtra(CallDataConst.CALL_ID))
            assertEquals("Telecom is not asked until the backend has answered", 0, placedWithTelecom())

            released()
            idle()

            assertEquals(1, placedWithTelecom())
            suspended.cancel()
        }

    // The backend holds the call already: the app is bringing it back after its own restart.
    @Test
    fun `a call the backend already holds is taken as it is and not placed again`() =
        runBlocking {
            val delegate = mock(PDelegateFlutterApi::class.java)
            service.flutterDelegateApi = delegate
            val suspended = start("c1")
            idle()

            CallkeepCore.instance.notifyConnectionEvent(
                CallLifecycleEvent.OngoingCall,
                CallMetadata(callId = "c1", handle = CallHandle("1002")).toBundle(),
            )
            idle()

            assertEquals("the start is answered as a success", null, withTimeout(1_000) { suspended.await() })
            shadowOf(service.mainLooper).idleFor(Duration.ofSeconds(2))
            assertEquals("Telecom is not asked for a call it already has", 0, placedWithTelecom())
        }

    @Test
    fun `the call is placed anyway when the backend does not answer`() =
        runBlocking {
            val suspended = start("c1")
            idle()
            assertEquals(0, placedWithTelecom())

            shadowOf(service.mainLooper).idleFor(Duration.ofSeconds(1))

            assertEquals(1, placedWithTelecom())
            suspended.cancel()
        }

    @Test
    fun `a late reply of the backend does not place the call twice`() =
        runBlocking {
            val suspended = start("c1")
            idle()
            shadowOf(service.mainLooper).idleFor(Duration.ofSeconds(1))

            released()
            idle()

            assertEquals(1, placedWithTelecom())
            suspended.cancel()
        }

    @Test
    fun `a refusal Telecom hands over without the call id answers the call that is waiting`() =
        runBlocking {
            val suspended = start("c1")
            idle()
            released()
            idle()

            CallkeepCore.instance.notifyConnectionEvent(
                CallLifecycleEvent.OutgoingFailure,
                FailureMetadata(null, "onCreateOutgoingConnectionFailed: null ConnectionRequest Bundle[]").toBundle(),
            )
            idle()

            // The timeout is five seconds; a second is far too short for the timer to be what
            // answered.
            val result = withTimeout(1_000) { suspended.await() }
            assertEquals(PCallRequestErrorEnum.UNENTITLED, result?.value)
        }

    @Test
    fun `a refusal of another call is not this call's answer`() =
        runBlocking {
            val suspended = start("c1")
            idle()
            released()
            idle()

            CallkeepCore.instance.notifyConnectionEvent(
                CallLifecycleEvent.OutgoingFailure,
                FailureMetadata(CallMetadata(callId = "another"), "refused").toBundle(),
            )
            idle()

            assertFalse(suspended.isCompleted)
            suspended.cancel()
        }

    @Test
    fun `no answer from Telecom ends the wait as a timeout`() =
        runBlocking {
            val suspended = start("c1")
            idle()
            released()
            idle()

            shadowOf(service.mainLooper).idleFor(Duration.ofSeconds(5))

            assertEquals(PCallRequestErrorEnum.TIMEOUT, withTimeout(1_000) { suspended.await() }?.value)
        }
}

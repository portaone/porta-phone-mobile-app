package com.webtrit.callkeep.services.core

import android.content.Context
import android.os.Build
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.webtrit.callkeep.PEndCallReasonEnum
import com.webtrit.callkeep.PIncomingCallError
import com.webtrit.callkeep.PIncomingCallErrorEnum
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.common.PendingBroadcastQueue
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.broadcaster.ConnectionEvent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentMatchers
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.times
import org.mockito.Mockito.verify
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * The app reporting a call ended is one fact for every engine: the core ends the call in the
 * backend at once and makes sure nothing presents it again or asks the app to end it twice.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class ReportCallEndedTest {
    private lateinit var router: CallServiceRouter
    private lateinit var tracker: MainProcessConnectionTracker
    private lateinit var core: InProcessCallkeepCore
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
    private val delivered = mutableListOf<ConnectionEvent>()

    @Before
    fun setUp() {
        ContextHolder.init(ApplicationProvider.getApplicationContext<Context>())
        PendingBroadcastQueue.clear()
        router = mock(CallServiceRouter::class.java)
        tracker = MainProcessConnectionTracker()
        core = InProcessCallkeepCore(tracker = tracker, routerInit = { router })
        core.addConnectionEventListener { event, _ -> delivered += event }
    }

    @After
    fun tearDown() {
        scope.cancel()
        core.endIncomingRegistrations()
        PendingBroadcastQueue.clear()
    }

    @Test
    fun `a reported end with no incoming-call service running leaves it a pending release`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)

        assertTrue(
            "a service started for this call afterwards must end it without showing it",
            PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")),
        )
    }

    @Test
    fun `a reported end terminates the call and ends it in the backend`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)

        assertTrue(core.isTerminated("c1"))
        verify(router).startDeclineCall(anyArgument())
    }

    @Test
    fun `an end the app never presented keeps a replay from presenting the call`() {
        // A decline by the user is kept like an end the app never presented, for now.
        for ((callId, reason) in listOf("c1" to PEndCallReasonEnum.MISSED_WHILE_CONNECTING, "c2" to PEndCallReasonEnum.DECLINED_BY_USER)) {
            core.reportCallEnded(CallMetadata(callId = callId), reason)

            assertTrue("$reason", core.wasEndedWithoutFlutterState(callId))
            event(CallLifecycleEvent.ReplayIncomingCall, callId)
            assertFalse("the replay of $reason must not reach the bridge", CallLifecycleEvent.ReplayIncomingCall in delivered)
            verify(router).cancelIncomingCall(callId)
        }
    }

    @Test
    fun `an end of a presented call leaves the id free for a new registration`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)

        assertFalse("a transfer-back reuses the id of a call the app knew", core.wasEndedWithoutFlutterState("c1"))
    }

    @Test
    fun `a reported end is remembered so nothing asks the app to end the call again`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)

        assertFalse("the end is already dispatched", core.markEndCallDispatched("c1"))
    }

    @Test
    fun `a reported end rejects a registration still waiting for Telecom`() {
        val waiting = report("c1")

        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)

        assertEquals(PIncomingCallErrorEnum.CALL_REJECTED_BY_SYSTEM, waiting.result()?.value)
        assertFalse(core.isPending("c1"))
    }

    @Test
    fun `a late push of a call the app reported ended is refused without a dispatch`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)

        val late = report("c1")

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, late.result()?.value)
        verify(router, never()).startIncomingCall(anyArgument(), anyArgument(), anyArgument())
    }

    @Test
    fun `an end reported off the main looper is terminal at once and rejects the waiting registration there`() {
        val waiting = report("c1")

        offMain { core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING) }

        assertTrue("the terminal fact must not wait for the main looper", core.isTerminated("c1"))
        assertTrue(core.wasEndedWithoutFlutterState("c1"))
        verify(router).startDeclineCall(anyArgument())
        idle()
        assertEquals(PIncomingCallErrorEnum.CALL_REJECTED_BY_SYSTEM, waiting.result()?.value)
        assertFalse(core.isPending("c1"))
    }

    @Test
    fun `an end reported off the main looper leaves the pending release once the main looper has looked`() {
        offMain { core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED) }

        assertFalse(
            "whether a service is running is only known on the main looper",
            PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")),
        )
        idle()
        assertTrue(PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")))
    }

    // A blind transfer repeated after the target missed the call offers the same id again.

    @Test
    fun `a new attempt offered after an end with no service running drops the release that end left`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)
        val endedAt = tracker.endedWithoutFlutterStateAtMs("c1")!!

        val attempt = report("c1", offeredAtMs = endedAt + 1)

        assertFalse("the new attempt waits for Telecom", attempt.isCompleted)
        assertTrue(core.isPending("c1"))
        assertFalse(core.wasEndedWithoutFlutterState("c1"))
        verify(router).startIncomingCall(anyArgument(), anyArgument(), anyArgument())
        assertFalse(
            "a service started for the new attempt must show it, not end it",
            PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")),
        )
    }

    @Test
    fun `a late copy offered before that end is refused and keeps the release`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)
        val endedAt = tracker.endedWithoutFlutterStateAtMs("c1")!!

        val late = report("c1", offeredAtMs = endedAt - 1)

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, late.result()?.value)
        assertTrue(core.wasEndedWithoutFlutterState("c1"))
        verify(router, never()).startIncomingCall(anyArgument(), anyArgument(), anyArgument())
        assertTrue(
            "a service started for the ended call must still end it without showing it",
            PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")),
        )
    }

    @Test
    fun `a report offered at the very moment of the end is refused as terminated`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.MISSED_WHILE_CONNECTING)
        val endedAt = tracker.endedWithoutFlutterStateAtMs("c1")!!

        val same = report("c1", offeredAtMs = endedAt)

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, same.result()?.value)
        assertEquals("only an offer strictly after the end is a new attempt", endedAt, tracker.endedWithoutFlutterStateAtMs("c1"))
        assertTrue(PendingBroadcastQueue.consume(PendingBroadcastQueue.incomingReleaseKey("c1")))
    }

    @Test
    fun `an offer time does not matter for a call whose end the app knew`() {
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)

        val reused = report("c1", offeredAtMs = 0)

        assertFalse("a transfer-back reuses the id and registers", reused.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    // The server names each offer of an id, and the push of an offer can arrive after the socket
    // has delivered the call and its end.

    @Test
    fun `a late push of an offer the app held and reported ended is refused, whatever the reason`() {
        for (reason in PEndCallReasonEnum.values()) {
            val callId = "held-$reason"
            ringing(callId, offerId = 100)
            core.reportCallEnded(CallMetadata(callId = callId), reason)
            idle()

            // An offer time long after the end: no clock decides this.
            val late = report(callId, offeredAtMs = Long.MAX_VALUE, offerId = 100)

            assertEquals("$reason", PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, late.result()?.value)
            verify(router, times(1)).startIncomingCall(withCallId(callId), anyArgument(), anyArgument())
        }
    }

    @Test
    fun `a new offer of the id after that end registers`() {
        ringing("c1", offerId = 100)
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)
        idle()

        val reused = report("c1", offeredAtMs = 0, offerId = 200)

        assertFalse("a transfer-back offers the id again under another identity", reused.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    @Test
    fun `a report with no offer identity after that end registers`() {
        ringing("c1", offerId = 100)
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)
        idle()

        val restored = report("c1")

        assertFalse("a server that names no offers, or a restored call, is not judged by the identity", restored.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    @Test
    fun `an end reported after the backend ended the call still names its offer`() {
        // The user declines in the system UI, or the ring times out: the backend ends the call
        // first and the app reports the end afterwards.
        ringing("c1", offerId = 100)
        event(CallLifecycleEvent.DeclineCall, "c1")
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.REMOTE_ENDED)
        idle()

        val late = report("c1", offerId = 100)

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, late.result()?.value)
    }

    @Test
    fun `a call released without a reported end can be reported again with the same offer`() {
        // A push session that lost its connection releases its call; the server may still be
        // offering it, and the app reports the same offer when it connects.
        ringing("c1", offerId = 100)
        core.startDeclineCall(CallMetadata(callId = "c1"))
        event(CallLifecycleEvent.DeclineCall, "c1")

        val again = report("c1", offerId = 100)

        assertFalse("the offer was never reported as ended", again.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    @Test
    fun `a later report of a live call does not rename the offer its end will name`() {
        // The push of the next offer of the id can arrive before the app has reported the end
        // of the current one: that end belongs to the offer the call was registered with.
        ringing("c1", offerId = 100)
        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_EXISTS, report("c1", offerId = 200).result()?.value)
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.UNANSWERED)
        idle()

        val next = report("c1", offerId = 200)

        assertFalse("the next offer must ring", next.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    @Test
    fun `the app's own report of an offer it reported ended registers`() {
        // The socket dropped while the answer was on its way: the app ended the call on its own,
        // the server did not, and the handshake after the reconnect lists the same offer.
        ringing("c1", offerId = 100)
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.UNANSWERED)
        idle()

        val listed = report("c1", offerId = 100, client = mock(CallEndListener::class.java))

        assertFalse("a refusal would make the app decline a live call on the server", listed.isCompleted)
        assertTrue(core.isPending("c1"))
    }

    @Test
    fun `a report that joins a registration still waiting for Telecom does not rename its offer`() {
        val first = report("c1", offerId = 100)
        val joined = report("c1", offerId = 200)
        event(CallLifecycleEvent.IncomingConnectionReported, "c1")
        assertEquals(null, first.result())
        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_EXISTS, joined.result()?.value)
        core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.UNANSWERED)
        idle()

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_TERMINATED, report("c1", offerId = 100).result()?.value)
        assertFalse("the offer that joined was never the attempt's", report("c1", offerId = 200).isCompleted)
    }

    @Test
    fun `an end reported off the main looper names its offer at once`() {
        ringing("c1", offerId = 100)

        offMain { core.reportCallEnded(CallMetadata(callId = "c1"), PEndCallReasonEnum.UNANSWERED) }

        assertTrue("a push can be registered before the main looper runs", tracker.isEndedOffer("c1", 100))
    }

    // A ringing call: registered and confirmed by Telecom.
    private fun ringing(
        callId: String,
        offerId: Long,
    ) {
        val result = report(callId, offerId = offerId)
        event(CallLifecycleEvent.IncomingConnectionReported, callId)
        assertEquals(null, result.result())
    }

    private fun withCallId(callId: String): CallMetadata {
        ArgumentMatchers.argThat<CallMetadata> { it?.callId == callId }
        return CallMetadata(callId = callId)
    }

    private fun offMain(block: () -> Unit) {
        val worker = Executors.newSingleThreadExecutor()
        try {
            worker.submit(block).get(5, TimeUnit.SECONDS)
        } finally {
            worker.shutdownNow()
        }
    }

    private fun report(
        callId: String,
        offeredAtMs: Long? = null,
        offerId: Long? = null,
        client: Any = "push",
    ): Deferred<PIncomingCallError?> = scope.async { core.registerIncomingCall(CallMetadata(callId = callId), client, offeredAtMs, offerId) }.also { idle() }

    private fun event(
        event: CallLifecycleEvent,
        callId: String,
    ) {
        core.notifyConnectionEvent(event, CallMetadata(callId = callId).toBundle())
        idle()
    }

    private fun idle() = shadowOf(Looper.getMainLooper()).idle()

    private fun Deferred<PIncomingCallError?>.result(): PIncomingCallError? {
        assertTrue("the registration should already be answered", isCompleted)
        return runBlocking { withTimeout(1_000) { await() } }
    }

    // A generic return avoids Kotlin inserting a null check for Mockito's matcher placeholder.
    private fun <T> anyArgument(): T = ArgumentMatchers.any()
}

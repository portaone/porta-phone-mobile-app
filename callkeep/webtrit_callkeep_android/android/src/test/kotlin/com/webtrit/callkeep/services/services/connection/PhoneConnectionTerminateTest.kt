package com.webtrit.callkeep.services.services.connection

import android.content.Context
import android.os.Build
import android.telecom.Connection
import android.telecom.DisconnectCause
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import com.webtrit.callkeep.services.broadcaster.ConnectionEvent
import com.webtrit.callkeep.services.services.connection.models.PerformDispatchHandle
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * Tests for [PhoneConnection.terminateWithCause] idempotency.
 *
 * Covers three scenarios:
 * 1. Normal disconnect - first call triggers full cleanup and dispatches the correct event.
 * 2. Already-disconnected (idempotent) - second call re-dispatches the original event without
 *    repeating cleanup, using the stored [DisconnectCause] as the source of truth.
 * 3. Race condition - remote hangup sets state to [Connection.STATE_DISCONNECTED] before
 *    [terminateWithCause] is invoked; the re-dispatch prevents the 5-second endCall timeout.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class PhoneConnectionTerminateTest {
    private val context: Context = RuntimeEnvironment.getApplication()

    // Captured dispatcher events — order matters for multi-call assertions.
    // ConnectionStateChanged is filtered out: these tests assert the termination event/cause
    // (HungUp vs DeclineCall) and its idempotency; the orthogonal state-mirror events emitted by
    // onStateChanged during setup/transitions are covered separately.
    private val dispatchedEvents = mutableListOf<ConnectionEvent>()
    private val dispatcher: PerformDispatchHandle = { event, _ ->
        if (event != CallLifecycleEvent.ConnectionStateChanged) dispatchedEvents.add(event)
    }

    // Count of onDisconnectCallback invocations.
    private var disconnectCallbackCount = 0
    private val onDisconnectCallback: (PhoneConnection) -> Unit = { disconnectCallbackCount++ }

    @Before
    fun setUp() {
        // NotificationManager internally accesses ContextHolder; initialize before each test.
        ContextHolder.init(context)
        dispatchedEvents.clear()
        disconnectCallbackCount = 0
    }

    /**
     * Factory that mirrors [PhoneConnectionService] incoming-call setup:
     * state starts as [Connection.STATE_RINGING].
     */
    private fun createRingingConnection(callId: String = "test-call"): PhoneConnection =
        PhoneConnection.createIncomingPhoneConnection(
            context = context,
            dispatcher = dispatcher,
            metadata = CallMetadata(callId = callId),
            onDisconnect = onDisconnectCallback,
            callGroup = TelecomCallGroup { emptyList() },
        )

    // -------------------------------------------------------------------------
    // Group 1: Normal disconnect (state != STATE_DISCONNECTED)
    // -------------------------------------------------------------------------

    @Test
    fun `terminateWithCause LOCAL dispatches HungUp, disconnects and cleans up once`() {
        val connection = createRingingConnection()

        connection.terminateWithCause(DisconnectCause(DisconnectCause.LOCAL))

        assertEquals(listOf(CallLifecycleEvent.HungUp), dispatchedEvents)
        assertEquals(Connection.STATE_DISCONNECTED, connection.state)
        assertEquals(1, disconnectCallbackCount)
    }

    @Test
    fun `terminateWithCause REMOTE dispatches DeclineCall`() {
        val connection = createRingingConnection()

        connection.terminateWithCause(DisconnectCause(DisconnectCause.REMOTE))

        assertEquals(listOf(CallLifecycleEvent.DeclineCall), dispatchedEvents)
    }

    @Test
    fun `terminateWithCause REJECTED dispatches HungUp not DeclineCall`() {
        val connection = createRingingConnection()

        connection.terminateWithCause(DisconnectCause(DisconnectCause.REJECTED))

        // REJECTED code != REMOTE -> falls into the HungUp branch
        assertEquals(listOf(CallLifecycleEvent.HungUp), dispatchedEvents)
    }

    // -------------------------------------------------------------------------
    // Group 2: Already-disconnected path (idempotency)
    //
    // Uses setDisconnected() to force STATE_DISCONNECTED without going through
    // the full onDisconnect() cleanup.  This isolates the else-branch behaviour.
    // -------------------------------------------------------------------------

    @Test
    fun `terminateWithCause when already DISCONNECTED with LOCAL stored re-dispatches HungUp without cleanup`() {
        val connection = createRingingConnection()
        connection.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))

        connection.terminateWithCause(DisconnectCause(DisconnectCause.LOCAL))

        assertEquals(listOf(CallLifecycleEvent.HungUp), dispatchedEvents)
        assertEquals("onDisconnect cleanup must not repeat", 0, disconnectCallbackCount)
    }

    @Test
    fun `stored REMOTE cause wins when second call arrives with LOCAL`() {
        val connection = createRingingConnection()

        connection.terminateWithCause(DisconnectCause(DisconnectCause.REMOTE)) // stores REMOTE
        connection.terminateWithCause(DisconnectCause(DisconnectCause.LOCAL)) // else branch

        assertEquals(
            "Both dispatches must use the original REMOTE cause",
            listOf(CallLifecycleEvent.DeclineCall, CallLifecycleEvent.DeclineCall),
            dispatchedEvents,
        )
    }

    @Test
    fun `stored LOCAL cause wins when second call arrives with REMOTE, cleanup runs once`() {
        val connection = createRingingConnection()

        connection.terminateWithCause(DisconnectCause(DisconnectCause.LOCAL)) // full path, stores LOCAL
        connection.terminateWithCause(DisconnectCause(DisconnectCause.REMOTE)) // else branch

        assertEquals(
            "Both dispatches must use the original LOCAL cause",
            listOf(CallLifecycleEvent.HungUp, CallLifecycleEvent.HungUp),
            dispatchedEvents,
        )
        assertEquals("onDisconnectCallback must fire only once", 1, disconnectCallbackCount)
    }

    // -------------------------------------------------------------------------
    // Group 3: Race condition - the core bug
    //
    // Scenario: remote party hangs up -> Telecom sets state to STATE_DISCONNECTED
    // (stores the cause) before Flutter's endCall registers its BroadcastReceiver.
    // Old code: terminateWithCause saw disconnected==true -> no broadcast -> 5 s timeout.
    // New code: else branch re-dispatches using stored cause -> instant confirmation.
    // -------------------------------------------------------------------------

    @Test
    fun `race - remote hangup before endCall - broadcast dispatched immediately, no cleanup again`() {
        val connection = createRingingConnection()

        // TIME 0: Telecom notifies remote hangup, sets state to DISCONNECTED with REMOTE cause.
        //         The HungUp/DeclineCall broadcast fired here, but Flutter's endCall receiver
        //         was not registered yet (it registers later during endCall processing).
        connection.setDisconnected(DisconnectCause(DisconnectCause.REMOTE))

        // TIME 1: Flutter's endCall arrives and calls terminateWithCause.
        //         Receiver is now registered, but the original broadcast was already missed.
        //         terminateWithCause must re-dispatch so the receiver fires immediately.
        //         Incoming cause is LOCAL, but the stored REMOTE cause wins.
        connection.terminateWithCause(DisconnectCause(DisconnectCause.LOCAL))

        // Broadcast fired - no 5-second timeout, endCall resolves immediately.
        assertEquals(listOf(CallLifecycleEvent.DeclineCall), dispatchedEvents)
        // onDisconnect() was never called (setDisconnected above), and the else branch must not call it.
        assertEquals(0, disconnectCallbackCount)
    }
}

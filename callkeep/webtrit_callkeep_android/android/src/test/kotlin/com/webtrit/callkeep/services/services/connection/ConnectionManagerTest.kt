package com.webtrit.callkeep.services.services.connection

import android.content.Context
import android.os.Build
import android.telecom.DisconnectCause
import com.webtrit.callkeep.PIncomingCallErrorEnum
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.services.connection.models.PerformDispatchHandle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * Unit tests for [ConnectionManager].
 *
 * Covers connection storage, state-based queries, duplicate guards,
 * and the [ConnectionManager.validateConnectionAddition] factory logic.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class ConnectionManagerTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val noop: PerformDispatchHandle = { _, _ -> }
    private val noopCallback: (PhoneConnection) -> Unit = {}

    private fun createManager() = ConnectionManager()

    private fun createRingingConnection(callId: String = "call-1"): PhoneConnection =
        PhoneConnection.createIncomingPhoneConnection(
            context = context,
            dispatcher = noop,
            metadata = CallMetadata(callId = callId),
            onDisconnect = noopCallback,
            callGroup = TelecomCallGroup { emptyList() },
        )

    @Before
    fun setUp() {
        ContextHolder.init(context)
        // Reset the global manager used by validateConnectionAddition
        ConnectionManager.instance = createManager()
    }

    // -------------------------------------------------------------------------
    // addConnection / getConnection
    // -------------------------------------------------------------------------

    @Test
    fun `addConnection stores a connection that the lookups then find`() {
        val manager = createManager()
        val conn = createRingingConnection()
        assertNull(manager.getConnection("call-1"))
        assertFalse(manager.isConnectionAlreadyExists("call-1"))

        manager.addConnection("call-1", conn)

        assertSame(conn, manager.getConnection("call-1"))
        assertTrue(manager.isConnectionAlreadyExists("call-1"))
        assertEquals("a ringing connection is in the live list", listOf(conn), manager.getConnections())
        assertNull(manager.getConnection("missing"))
        assertFalse(manager.isConnectionAlreadyExists("missing"))
    }

    @Test
    fun `addConnection does not overwrite an existing entry for the same callId`() {
        val manager = createManager()
        val first = createRingingConnection()
        val second = createRingingConnection()

        manager.addConnection("call-1", first)
        manager.addConnection("call-1", second)

        assertSame("first connection must be preserved", first, manager.getConnection("call-1"))
    }

    // -------------------------------------------------------------------------
    // isExistsIncomingConnection
    // -------------------------------------------------------------------------

    @Test
    fun `isExistsIncomingConnection is true only while a connection is not disconnected`() {
        val manager = createManager()
        assertFalse("empty manager", manager.isExistsIncomingConnection())
        val conn = createRingingConnection()
        manager.addConnection("call-1", conn)
        assertTrue("ringing connection", manager.isExistsIncomingConnection())

        conn.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))

        assertFalse("all connections disconnected", manager.isExistsIncomingConnection())
    }

    // -------------------------------------------------------------------------
    // isConnectionDisconnected
    // -------------------------------------------------------------------------

    @Test
    fun `isConnectionDisconnected follows the connection state`() {
        val manager = createManager()
        val conn = createRingingConnection()
        manager.addConnection("call-1", conn)
        assertFalse(manager.isConnectionDisconnected("call-1"))

        conn.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))

        assertTrue(manager.isConnectionDisconnected("call-1"))
    }

    // -------------------------------------------------------------------------
    // getConnections (active only)
    // -------------------------------------------------------------------------

    @Test
    fun `getConnections excludes disconnected connections`() {
        val manager = createManager()
        val conn = createRingingConnection()
        manager.addConnection("call-1", conn)
        conn.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))

        assertTrue("disconnected connection must not appear in active list", manager.getConnections().isEmpty())
    }

    // -------------------------------------------------------------------------
    // getActiveConnection
    // -------------------------------------------------------------------------

    @Test
    fun `getActiveConnection returns null when no connection is in STATE_ACTIVE`() {
        val manager = createManager()
        manager.addConnection("call-1", createRingingConnection())
        assertNull(manager.getActiveConnection())
    }

    // -------------------------------------------------------------------------
    // cleanConnections
    // -------------------------------------------------------------------------

    @Test
    fun `cleanConnections empties the manager`() {
        val manager = createManager()
        manager.addConnection("call-1", createRingingConnection("call-1"))
        manager.addConnection("call-2", createRingingConnection("call-2"))

        manager.cleanConnections()

        assertFalse(manager.isConnectionAlreadyExists("call-1"))
        assertFalse(manager.isConnectionAlreadyExists("call-2"))
    }

    // -------------------------------------------------------------------------
    // validateConnectionAddition
    // -------------------------------------------------------------------------

    @Test
    fun `validateConnectionAddition calls onSuccess for a disconnected callId - reuse allowed`() {
        // A STATE_DISCONNECTED connection is treated as absent so that the same callId can be
        // reused for a new incoming call (e.g. blind transfer-back). The stale entry is removed
        // and the callId is reserved as pending - onSuccess must be called.
        val manager = createManager()
        val conn = createRingingConnection("call-1")
        manager.addConnection("call-1", conn)
        conn.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))
        ConnectionManager.instance = manager

        var success = false
        ConnectionManager.validateConnectionAddition(
            metadata = CallMetadata(callId = "call-1"),
            onSuccess = { success = true },
            onError = { },
        )

        assertTrue(success)
    }

    @Test
    fun `validateConnectionAddition calls onError ALREADY_EXISTS for an active ringing callId`() {
        val manager = createManager()
        manager.addConnection("call-1", createRingingConnection("call-1"))
        ConnectionManager.instance = manager

        var errorEnum: PIncomingCallErrorEnum? = null
        ConnectionManager.validateConnectionAddition(
            metadata = CallMetadata(callId = "call-1"),
            onSuccess = { },
            onError = { errorEnum = it.value },
        )

        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_EXISTS, errorEnum)
    }

    // -------------------------------------------------------------------------
    // pendingCallIds / removePending - regression for push-then-main-process bug
    // -------------------------------------------------------------------------

    /**
     * Regression: onCreateIncomingConnection must call removePending() after addConnection().
     *
     * Scenario:
     *  1. Push isolate calls reportNewIncomingCall -> checkAndReservePending adds callId to
     *     pendingCallIds and returns null (success).
     *  2. onCreateIncomingConnection fires -> addConnection + removePending (the fix).
     *  3. Push isolate auto-answers -> hasAnswered = true.
     *  4. Main process CallBloc calls reportNewIncomingCall again (e.g. ~6 s later).
     *
     * Expected: checkAndReservePending sees callId in connections with hasAnswered=true and
     * returns CALL_ID_ALREADY_EXISTS_AND_ANSWERED, NOT CALL_ID_ALREADY_EXISTS.
     *
     * Without the fix (removePending never called), the callId is still in pendingCallIds so
     * the first branch of the when-expression fires and returns CALL_ID_ALREADY_EXISTS -
     * causing Flutter to treat the second report as a generic duplicate instead of recognising
     * that the call is already active and answered.
     */
    @Test
    fun `checkAndReservePending returns ALREADY_EXISTS_AND_ANSWERED after pending is removed and connection answered`() {
        val manager = createManager()
        val callId = "call-push-1"

        // Step 1: push isolate reserves the callId as pending.
        val reserveResult = manager.checkAndReservePending(callId)
        assertNull("initial reservation must succeed", reserveResult)

        // Step 2: onCreateIncomingConnection fires - add connection then remove pending (the fix).
        val conn = createRingingConnection(callId)
        manager.addConnection(callId, conn)
        manager.removePending(callId) // <- this is the fix under test

        // Step 3: push isolate answers the call.
        conn.onAnswer()
        assertTrue("connection must be marked as answered", conn.hasAnswered)

        // Step 4: main process CallBloc calls reportNewIncomingCall again.
        var errorEnum: PIncomingCallErrorEnum? = null
        ConnectionManager.instance = manager
        ConnectionManager.validateConnectionAddition(
            metadata = CallMetadata(callId = callId),
            onSuccess = { },
            onError = { errorEnum = it.value },
        )

        assertEquals(
            "must return CALL_ID_ALREADY_EXISTS_AND_ANSWERED so Flutter knows the call is active",
            PIncomingCallErrorEnum.CALL_ID_ALREADY_EXISTS_AND_ANSWERED,
            errorEnum,
        )
    }

    // -------------------------------------------------------------------------
    // hasActiveOrHoldingConnection
    // -------------------------------------------------------------------------

    // The empty, active, held and after-disconnect states are checked end to end by
    // PhoneConnectionCallWaitingTest, through the ringtone or call-waiting tone they choose.
    @Test
    fun `hasActiveOrHoldingConnection returns false when connection is ringing`() {
        val manager = createManager()
        manager.addConnection("call-1", createRingingConnection())
        assertFalse(manager.hasActiveOrHoldingConnection())
    }

    // -------------------------------------------------------------------------
    // pendingCallIds - basic behaviour
    // -------------------------------------------------------------------------

    @Test
    fun `a new callId is reserved as pending until removePending`() {
        val manager = createManager()
        ConnectionManager.instance = manager
        assertNull(manager.checkAndReservePending("call-p"))
        assertTrue(manager.isPending("call-p"))

        var success = false
        ConnectionManager.validateConnectionAddition(
            metadata = CallMetadata(callId = "new-call"),
            onSuccess = { success = true },
            onError = { },
        )
        assertTrue("validateConnectionAddition succeeds for a brand-new callId", success)
        assertTrue(manager.isPending("new-call"))

        manager.removePending("call-p")
        assertFalse(manager.isPending("call-p"))
    }

    @Test
    fun `checkAndReservePending returns ALREADY_EXISTS for a callId reserved twice`() {
        val manager = createManager()
        manager.checkAndReservePending("call-p")
        val second = manager.checkAndReservePending("call-p")
        assertEquals(PIncomingCallErrorEnum.CALL_ID_ALREADY_EXISTS, second)
    }
}

package com.webtrit.callkeep.services.core

import com.webtrit.callkeep.PCallkeepConnectionState
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallMetadata
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Unit tests for [MainProcessConnectionTracker].
 *
 * Covers the full call lifecycle: addPending -> promote -> markAnswered -> markTerminated,
 * deferred-answer reservation, tearDown drain, and clear.
 */
class MainProcessConnectionTrackerTest {
    private lateinit var tracker: MainProcessConnectionTracker

    private fun metadata(callId: String = "call-1") = CallMetadata(callId = callId)

    @Before
    fun setUp() {
        tracker = MainProcessConnectionTracker()
    }

    // -------------------------------------------------------------------------
    // addPending
    // -------------------------------------------------------------------------

    @Test
    fun `addPending — returns true when newly inserted`() {
        assertTrue(tracker.addPending("call-1"))
    }

    @Test
    fun `addPending — returns false when already pending`() {
        tracker.addPending("call-1")
        assertFalse(tracker.addPending("call-1"))
    }

    @Test
    fun `addPending — isTerminated returns false`() {
        tracker.addPending("call-1")
        assertFalse(tracker.isTerminated("call-1"))
    }

    @Test
    fun `addPending - neither get nor getAll sees the call before promote`() {
        tracker.addPending("call-1")
        assertNull(tracker.get("call-1"))
        assertTrue(tracker.getAll().isEmpty())
    }

    // -------------------------------------------------------------------------
    // promote
    // -------------------------------------------------------------------------

    @Test
    fun `promote without prior addPending — still registers the call`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        assertTrue(tracker.exists("call-1"))
        assertFalse(tracker.isPending("call-1"))
    }

    // -------------------------------------------------------------------------
    // updateState (state mirror)
    // -------------------------------------------------------------------------

    @Test
    fun `updateState — mirrors local state into the pigeon state for a promoted call`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.updateState("call-1", CallConnectionState.ACTIVE)
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
    }

    @Test
    fun `updateState — maps HOLDING`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_ACTIVE)
        tracker.updateState("call-1", CallConnectionState.HOLDING)
        assertEquals(PCallkeepConnectionState.STATE_HOLDING, tracker.getState("call-1"))
    }

    @Test
    fun `updateState — writes state unconditionally (survives addPending reset, like the old stampers)`() {
        // Not gated on connections membership: this is required so the cold-start "already answered"
        // detection (reportNewIncomingCall) still sees STATE_ACTIVE after an addPending() that clears
        // the answeredCallIds guard but not connectionStates.
        tracker.updateState("call-1", CallConnectionState.ACTIVE)
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
        // It mirrors state only; it does not register the call into connections.
        assertFalse(tracker.exists("call-1"))
    }

    @Test
    fun `updateState — state set before promote is preserved (not a registration)`() {
        tracker.addPending("call-1")
        tracker.updateState("call-1", CallConnectionState.ACTIVE)
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
    }

    @Test
    fun `updateState — state-only callId reads as terminated (seen and gone)`() {
        // A ConnectionStateChanged that arrives for a callId in no active set leaves only the
        // connectionStates entry behind. The derived formula must classify such a call as
        // "observed and gone" (isTerminated == true), NOT as unknown: endCall relies on the
        // isTerminated branch to re-notify Flutter for it, and deliverIncomingToDelegate relies
        // on it to skip seeding a dead call.
        tracker.updateState("call-1", CallConnectionState.ACTIVE)
        assertTrue(tracker.isTerminated("call-1"))
    }

    @Test
    fun `updateState — then addPending keeps the mirrored state (cold-start adoption order)`() {
        // The actual cold-start adoption order: the ConnectionStateChanged replay mirrors ACTIVE
        // first, the signaling-driven registration calls addPending afterwards. addPending resets
        // the per-call guards but must NOT touch the mirrored state — reportNewIncomingCall's
        // CALL_ID_ALREADY_EXISTS branch reads getState() == STATE_ACTIVE after exactly this
        // sequence to adopt the already-answered call.
        tracker.updateState("call-1", CallConnectionState.ACTIVE)
        tracker.addPending("call-1")
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
        // The resurrected pending entry also flips derived termination back off.
        assertFalse(tracker.isTerminated("call-1"))
    }

    // -------------------------------------------------------------------------
    // markAnswered
    // -------------------------------------------------------------------------

    @Test
    fun `markAnswered — exists remains true`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markAnswered("call-1")
        assertTrue(tracker.exists("call-1"))
    }

    // -------------------------------------------------------------------------
    // markTerminated
    // -------------------------------------------------------------------------

    @Test
    fun `markTerminated - the call reads as terminated, unregistered and DISCONNECTED`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markTerminated("call-1")
        assertTrue(tracker.isTerminated("call-1"))
        assertFalse(tracker.exists("call-1"))
        assertEquals(PCallkeepConnectionState.STATE_DISCONNECTED, tracker.getState("call-1"))
    }

    @Test
    fun `markTerminated — isPending becomes false`() {
        tracker.addPending("call-1")
        tracker.markTerminated("call-1")
        assertFalse(tracker.isPending("call-1"))
    }

    @Test
    fun `markTerminated — isAnswered becomes false`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markAnswered("call-1")
        tracker.markTerminated("call-1")
        assertFalse(tracker.isAnswered("call-1"))
    }

    @Test
    fun `markTerminated — getAll excludes the call`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.promote("call-2", metadata("call-2"), PCallkeepConnectionState.STATE_DIALING)
        assertEquals(setOf("call-1", "call-2"), tracker.getAll().map { it.callId }.toSet())
        tracker.markTerminated("call-1")
        val allIds = tracker.getAll().map { it.callId }
        assertFalse(allIds.contains("call-1"))
        assertTrue(allIds.contains("call-2"))
    }

    @Test
    fun `markTerminated — clears pending answer reservation`() {
        tracker.addPending("call-1")
        tracker.reserveAnswer("call-1")
        tracker.markTerminated("call-1")
        // consumeAnswer must return false: reservation was cleared by markTerminated
        assertFalse(tracker.consumeAnswer("call-1"))
    }

    // (hold state is now mirrored via updateState(CallConnectionState.HOLDING/ACTIVE) — see the
    // updateState tests above; the removed markHeld stamper no longer exists.)

    // -------------------------------------------------------------------------
    // toPCallkeepConnection
    // -------------------------------------------------------------------------

    @Test
    fun `toPCallkeepConnection — returns null for unknown callId`() {
        assertNull(tracker.toPCallkeepConnection("unknown"))
    }

    @Test
    fun `toPCallkeepConnection — returns connection with correct callId and state`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        val connection = tracker.toPCallkeepConnection("call-1")
        assertNotNull(connection)
        assertEquals("call-1", connection!!.callId)
        assertEquals(PCallkeepConnectionState.STATE_RINGING, connection.state)
    }

    @Test
    fun `toPCallkeepConnection — returns null after markTerminated`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markTerminated("call-1")
        assertNull(tracker.toPCallkeepConnection("call-1"))
    }

    // -------------------------------------------------------------------------
    // removePending
    // -------------------------------------------------------------------------

    @Test
    fun `removePending — drainUnconnectedPendingCallIds excludes removed call`() {
        tracker.addPending("call-1")
        tracker.addPending("call-2")
        tracker.removePending("call-1")
        assertFalse(tracker.isPending("call-1"))
        val drained = tracker.drainUnconnectedPendingCallIds()
        assertFalse(drained.contains("call-1"))
        assertTrue(drained.contains("call-2"))
    }

    // -------------------------------------------------------------------------
    // getPendingCallIds
    // -------------------------------------------------------------------------

    @Test
    fun `getPendingCallIds — returns all pending callIds`() {
        tracker.addPending("call-1")
        tracker.addPending("call-2")
        assertEquals(setOf("call-1", "call-2"), tracker.getPendingCallIds())
    }

    @Test
    fun `getPendingCallIds — does not include promoted calls`() {
        tracker.addPending("call-pending")
        tracker.addPending("call-promoted")
        tracker.promote("call-promoted", metadata("call-promoted"), PCallkeepConnectionState.STATE_RINGING)
        assertFalse(tracker.getPendingCallIds().contains("call-promoted"))
        assertTrue(tracker.getPendingCallIds().contains("call-pending"))
    }

    @Test
    fun `getPendingCallIds — is non-destructive`() {
        tracker.addPending("call-1")
        tracker.getPendingCallIds()
        assertTrue(tracker.isPending("call-1"))
        assertEquals(setOf("call-1"), tracker.getPendingCallIds())
    }

    // -------------------------------------------------------------------------
    // reserveAnswer / consumeAnswer
    // -------------------------------------------------------------------------

    @Test
    fun `reserveAnswer then consumeAnswer returns true and clears`() {
        tracker.reserveAnswer("call-1")
        assertTrue(tracker.consumeAnswer("call-1"))
        assertFalse(tracker.consumeAnswer("call-1"))
    }

    @Test
    fun `consumeAnswer without reserveAnswer returns false`() {
        assertFalse(tracker.consumeAnswer("call-1"))
    }

    // -------------------------------------------------------------------------
    // drainUnconnectedPendingCallIds
    // -------------------------------------------------------------------------

    @Test
    fun `drainUnconnectedPendingCallIds - returns all pending callIds and unmarks them`() {
        tracker.addPending("call-1")
        tracker.addPending("call-2")
        val drained = tracker.drainUnconnectedPendingCallIds()
        assertEquals(setOf("call-1", "call-2"), drained)
        assertFalse(tracker.isPending("call-1"))
        assertFalse(tracker.isPending("call-2"))
    }

    @Test
    fun `drainUnconnectedPendingCallIds — promoted calls are not drained`() {
        tracker.addPending("call-pending")
        tracker.addPending("call-promoted")
        tracker.promote("call-promoted", metadata("call-promoted"), PCallkeepConnectionState.STATE_RINGING)
        val drained = tracker.drainUnconnectedPendingCallIds()
        assertFalse(drained.contains("call-promoted"))
        assertTrue(drained.contains("call-pending"))
    }

    // -------------------------------------------------------------------------
    // clear
    // -------------------------------------------------------------------------

    @Test
    fun `clear — resets all state`() {
        tracker.addPending("call-1")
        tracker.promote("call-2", metadata("call-2"), PCallkeepConnectionState.STATE_RINGING)
        tracker.markAnswered("call-2")
        tracker.markTerminated("call-1")
        tracker.reserveAnswer("call-3")
        tracker.addPending("call-4")

        tracker.clear()

        assertTrue(tracker.getAll().isEmpty())
        assertFalse(tracker.isPending("call-1"))
        assertTrue(tracker.getPendingCallIds().isEmpty())
        assertFalse(tracker.exists("call-2"))
        // After clear, connectionStates is also cleared — unknown callIds are NOT considered terminated.
        assertFalse(tracker.isTerminated("call-1"))
        assertFalse(tracker.consumeAnswer("call-3"))
    }

    // -------------------------------------------------------------------------
    // multiple calls lifecycle
    // -------------------------------------------------------------------------

    @Test
    fun `full lifecycle — incoming call from pending to terminated`() {
        val id = "call-lifecycle"
        val meta = metadata(id)

        tracker.addPending(id)
        assertTrue(tracker.isPending(id))
        assertFalse(tracker.exists(id)) // not yet promoted, so not in connections

        tracker.promote(id, meta, PCallkeepConnectionState.STATE_RINGING)
        assertFalse(tracker.isPending(id))
        assertEquals(PCallkeepConnectionState.STATE_RINGING, tracker.getState(id))

        tracker.markAnswered(id)
        assertTrue(tracker.isAnswered(id))
        // markAnswered is a guard only; the ACTIVE state arrives via the mirror (updateState),
        // mirroring the real flow (onStateChanged ACTIVE / Standalone explicit emit).
        assertEquals(PCallkeepConnectionState.STATE_RINGING, tracker.getState(id))
        tracker.updateState(id, CallConnectionState.ACTIVE)
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState(id))

        tracker.markTerminated(id)
        assertFalse(tracker.exists(id))
        assertTrue(tracker.isTerminated(id))
        assertEquals(PCallkeepConnectionState.STATE_DISCONNECTED, tracker.getState(id))
    }

    // -------------------------------------------------------------------------
    // callId reuse within the same session
    // -------------------------------------------------------------------------

    @Test
    fun `addPending after markTerminated — isTerminated resets to false`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markTerminated("call-1")
        assertTrue(tracker.isTerminated("call-1"))

        // Same callId reused for a new incoming call
        tracker.addPending("call-1")
        assertFalse(tracker.isTerminated("call-1"))
        assertTrue(tracker.isPending("call-1"))
    }

    @Test
    fun `promote after markTerminated — isTerminated resets to false`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.markAnswered("call-1")
        tracker.markTerminated("call-1")
        assertTrue(tracker.isTerminated("call-1"))

        // Same callId re-promoted (push path — no addPending)
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        assertFalse(tracker.isTerminated("call-1"))
        assertFalse(tracker.isAnswered("call-1"))
        assertTrue(tracker.exists("call-1"))
    }

    @Test
    fun `addPending on a reused callId - drops an answer reserved for the previous call`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.reserveAnswer("call-1")

        // Same callId reused for a new incoming call while the old reservation is still set
        tracker.addPending("call-1")
        assertFalse(tracker.consumeAnswer("call-1"))
    }

    // -------------------------------------------------------------------------
    // cold-start race: markAnswered before addPending/promote
    //
    // Reproduces the scenario where ReplayConnectionStates fires
    // handleCSReportAnswerCall during ForegroundService.onCreate (marking the
    // call answered via markAnswered) before reportNewIncomingCall arrives
    // from the signaling layer and calls addPending/promote.
    //
    // ForegroundService.reportNewIncomingCall checks isAnswered() in its early
    // guard and must see true so that the CALL_ID_ALREADY_EXISTS_AND_ANSWERED
    // branch fires. The fix then calls promote() + markAnswered() + performAnswerCall
    // to adopt the call without another Telecom round-trip.
    // -------------------------------------------------------------------------

    @Test
    fun `cold-start - markAnswered without prior promote - not registered, not pending, not listed`() {
        // The call is answered in Telecom but not yet in the tracker's connections map.
        // reportNewIncomingCall's early check uses isAnswered(), not exists(); tearDown's
        // getAll() would miss it if the fix did not call promote() afterward.
        tracker.markAnswered("call-1")
        assertFalse(tracker.exists("call-1"))
        assertFalse(tracker.isPending("call-1"))
        assertTrue(tracker.getAll().isEmpty())
    }

    @Test
    fun `cold-start — promote after markAnswered clears isAnswered — must re-mark`() {
        // promote() resets answeredCallIds per its existing contract (guards against
        // stale answered state on callId reuse). The fix must call markAnswered()
        // AFTER promote() to restore the answered flag.
        tracker.markAnswered("call-1")
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_ACTIVE)

        assertTrue(tracker.exists("call-1"))
        assertFalse(tracker.isAnswered("call-1")) // cleared by promote — caller must re-mark
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
    }

    @Test
    fun `cold-start — full fix sequence — promote then markAnswered leaves tracker consistent`() {
        // Verifies the exact sequence executed by the ALREADY_ANSWERED branch fix:
        //   1. markAnswered()           <- ReplayConnectionStates (cold-start)
        //   2. promote(STATE_ACTIVE)    <- fix step 1
        //   3. markAnswered()           <- fix step 2 (re-mark after promote clears it)
        tracker.markAnswered("call-1") // cold-start
        assertTrue(tracker.isAnswered("call-1"))

        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_ACTIVE) // fix 1
        tracker.markAnswered("call-1") // fix 2

        assertTrue(tracker.exists("call-1"))
        assertTrue(tracker.isAnswered("call-1"))
        assertFalse(tracker.isPending("call-1"))
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
        // tearDown sees the adopted call once: in getAll (performEndCall), not in the drain.
        assertEquals(listOf("call-1"), tracker.getAll().map { it.callId })
        assertFalse(tracker.drainUnconnectedPendingCallIds().contains("call-1"))
    }

    // -------------------------------------------------------------------------
    // setOffer / markOfferEnded / isEndedOffer (the server's identity of an offer)
    // -------------------------------------------------------------------------

    @Test
    fun `isEndedOffer - only the offer marked ended, and never a report without an identity`() {
        tracker.setOffer("call-1", 100)
        assertFalse("registered, not ended", tracker.isEndedOffer("call-1", 100))

        tracker.markOfferEnded("call-1")

        assertTrue(tracker.isEndedOffer("call-1", 100))
        assertFalse("another offer of the id", tracker.isEndedOffer("call-1", 200))
        assertFalse("no identity", tracker.isEndedOffer("call-1", null))
        assertFalse("another call", tracker.isEndedOffer("call-2", 100))
    }

    @Test
    fun `markOfferEnded - an attempt without an identity leaves the earlier ended offer`() {
        tracker.setOffer("call-1", 100)
        tracker.markOfferEnded("call-1")

        tracker.setOffer("call-1", null)
        tracker.markOfferEnded("call-1")

        assertTrue(tracker.isEndedOffer("call-1", 100))
    }

    @Test
    fun `markOfferEnded - nothing to mark for a call never registered`() {
        tracker.markOfferEnded("call-1")

        assertFalse(tracker.isEndedOffer("call-1", 100))
    }

    @Test
    fun `the offer of a call survives its termination, and the ended offer a new attempt`() {
        tracker.setOffer("call-1", 100)
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        // The backend ends the call before the app reports its end.
        tracker.markTerminated("call-1")
        tracker.markOfferEnded("call-1")
        assertTrue(tracker.isEndedOffer("call-1", 100))

        tracker.setOffer("call-1", 200)
        tracker.addPending("call-1")
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)

        assertTrue("a late copy of the first offer is still known", tracker.isEndedOffer("call-1", 100))
        assertFalse(tracker.isEndedOffer("call-1", 200))
    }

    @Test
    fun `clear - drops the ended offer`() {
        tracker.setOffer("call-1", 100)
        tracker.markOfferEnded("call-1")

        tracker.clear()

        assertFalse(tracker.isEndedOffer("call-1", 100))
    }

    // -------------------------------------------------------------------------
    // markEndedWithoutFlutterState / wasEndedWithoutFlutterState (ghost-call suppression)
    // -------------------------------------------------------------------------

    @Test
    fun `wasEndedWithoutFlutterState - an unmarked call has no mark and no time, also after clearEnded`() {
        assertFalse(tracker.wasEndedWithoutFlutterState("call-1"))
        assertNull(tracker.endedWithoutFlutterStateAtMs("call-1"))

        tracker.clearEndedWithoutFlutterState("call-1")

        assertFalse(tracker.wasEndedWithoutFlutterState("call-1"))
        assertNull(tracker.endedWithoutFlutterStateAtMs("call-1"))
    }

    @Test
    fun `markEndedWithoutFlutterState — only the marked id is flagged`() {
        tracker.markEndedWithoutFlutterState("call-1")
        assertFalse(tracker.wasEndedWithoutFlutterState("call-2"))
        assertTrue(tracker.wasEndedWithoutFlutterState("call-1"))
    }

    @Test
    fun `clear - drops the ended mark and its time`() {
        tracker.markEndedWithoutFlutterState("call-1")
        tracker.clear()
        assertFalse(tracker.wasEndedWithoutFlutterState("call-1"))
        assertNull(tracker.endedWithoutFlutterStateAtMs("call-1"))
    }

    // -------------------------------------------------------------------------
    // endedWithoutFlutterStateAtMs / clearEndedWithoutFlutterState (time of the end, new attempt)
    // -------------------------------------------------------------------------

    @Test
    fun `endedWithoutFlutterStateAtMs — the wall clock time of the mark`() {
        val before = System.currentTimeMillis()
        tracker.markEndedWithoutFlutterState("call-1")
        val after = System.currentTimeMillis()

        val endedAt = tracker.endedWithoutFlutterStateAtMs("call-1")

        assertNotNull(endedAt)
        assertTrue("$endedAt is not between $before and $after", endedAt!! in before..after)
    }

    @Test
    fun `endedWithoutFlutterStateAtMs — a second mark keeps the time of the later end`() {
        tracker.markEndedWithoutFlutterState("call-1")
        val first = tracker.endedWithoutFlutterStateAtMs("call-1")!!
        Thread.sleep(5)

        tracker.markEndedWithoutFlutterState("call-1")

        assertTrue(tracker.endedWithoutFlutterStateAtMs("call-1")!! > first)
    }

    @Test
    fun `clearEndedWithoutFlutterState — removes the mark and its time`() {
        tracker.markEndedWithoutFlutterState("call-1")

        tracker.clearEndedWithoutFlutterState("call-1")

        assertFalse(tracker.wasEndedWithoutFlutterState("call-1"))
        assertNull(tracker.endedWithoutFlutterStateAtMs("call-1"))
    }

    @Test
    fun `clearEndedWithoutFlutterState — leaves the mark of another call`() {
        tracker.markEndedWithoutFlutterState("call-1")
        tracker.markEndedWithoutFlutterState("call-2")

        tracker.clearEndedWithoutFlutterState("call-1")

        assertTrue(tracker.wasEndedWithoutFlutterState("call-2"))
        assertNotNull(tracker.endedWithoutFlutterStateAtMs("call-2"))
    }

    @Test
    fun `endedWithoutFlutterStateAtMs — survives addPending, promote and markTerminated`() {
        // A transfer-back reuses a call the app knew, so its end is never marked: the lifecycle
        // resets do not touch the mark, only a new attempt or tearDown clears it.
        tracker.markEndedWithoutFlutterState("call-1")
        val endedAt = tracker.endedWithoutFlutterStateAtMs("call-1")

        tracker.addPending("call-1")
        assertEquals(endedAt, tracker.endedWithoutFlutterStateAtMs("call-1"))
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        assertEquals(endedAt, tracker.endedWithoutFlutterStateAtMs("call-1"))
        tracker.markTerminated("call-1")
        assertEquals(endedAt, tracker.endedWithoutFlutterStateAtMs("call-1"))
        assertTrue(tracker.wasEndedWithoutFlutterState("call-1"))
    }

    // -------------------------------------------------------------------------
    // Dual state: registered AND pending at once (push-path re-registration)
    //
    // The push isolate calls addPending without a duplicate check, so a call the
    // app already promoted can legitimately become pending again for the duration
    // of the backend round-trip. These tests pin the CURRENT semantics of that
    // window; a future tightening that rejects the re-registration early must
    // consciously update them.
    // -------------------------------------------------------------------------

    @Test
    fun `addPending after promote — call is registered and pending at once`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        assertTrue(tracker.addPending("call-1"))
        assertTrue(tracker.exists("call-1"))
        assertTrue(tracker.isPending("call-1"))
        assertFalse(tracker.isTerminated("call-1"))
    }

    @Test
    fun `addPending after promote — removePending rollback returns to promoted-only`() {
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.addPending("call-1")
        tracker.removePending("call-1")
        assertTrue(tracker.exists("call-1"))
        assertFalse(tracker.isPending("call-1"))
        // Neither the metadata nor the mirrored state was lost along the way.
        assertNotNull(tracker.get("call-1"))
        assertEquals(PCallkeepConnectionState.STATE_RINGING, tracker.getState("call-1"))
    }

    @Test
    fun `drainUnconnectedPendingCallIds — drains a registered-and-pending call`() {
        // Faithful current behavior: the drain takes EVERY pending id, including one
        // that is also promoted (the dual-state window). tearDown thus lists such a
        // call both as active and as unconnected-pending — documented, not desired.
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_RINGING)
        tracker.addPending("call-1")
        assertEquals(setOf("call-1"), tracker.drainUnconnectedPendingCallIds())
        assertTrue(tracker.exists("call-1"))
        assertFalse(tracker.isPending("call-1"))
    }

    // -------------------------------------------------------------------------
    // Callback guards (tracker-level)
    // -------------------------------------------------------------------------

    @Test
    fun `consumeDirectNotified — consumes the mark on first read`() {
        tracker.markDirectNotified("call-1")
        assertTrue(tracker.consumeDirectNotified("call-1"))
        assertFalse(tracker.consumeDirectNotified("call-1"))
    }

    @Test
    fun `markTerminated — leaves callback guards untouched`() {
        // Termination clears the lifecycle facts but NOT the dispatch guards: the
        // HungUp handler marks endCallDispatched while terminating, and a later
        // explicit endCall must still see the mark (false = already dispatched).
        tracker.promote("call-1", metadata(), PCallkeepConnectionState.STATE_ACTIVE)
        assertTrue(tracker.markEndCallDispatched("call-1"))
        tracker.markDirectNotified("call-1")
        tracker.markTerminated("call-1")
        assertFalse(tracker.markEndCallDispatched("call-1"))
        assertTrue(tracker.consumeDirectNotified("call-1"))
    }

    // -------------------------------------------------------------------------
    // updateMetadata (mid-call merge)
    // -------------------------------------------------------------------------

    @Test
    fun `updateMetadata — no-op while the call is not promoted`() {
        tracker.addPending("call-1")
        tracker.updateMetadata(CallMetadata(callId = "call-1", hasVideo = true))
        assertNull(tracker.get("call-1"))
        assertTrue(tracker.isPending("call-1"))
    }

    @Test
    fun `updateMetadata — merges into the promoted record and keeps unrelated fields`() {
        tracker.promote("call-1", CallMetadata(callId = "call-1", displayName = "Alice"), PCallkeepConnectionState.STATE_ACTIVE)
        tracker.updateMetadata(CallMetadata(callId = "call-1", hasVideo = true))
        val merged = tracker.get("call-1")
        assertNotNull(merged)
        assertEquals(true, merged?.hasVideo)
        assertEquals("Alice", merged?.displayName)
        // The merge touches only the metadata: state and registration are intact.
        assertEquals(PCallkeepConnectionState.STATE_ACTIVE, tracker.getState("call-1"))
        assertTrue(tracker.exists("call-1"))
    }

    // -------------------------------------------------------------------------
    // Atomicity: the whole point of the record model
    // -------------------------------------------------------------------------

    @Test
    fun `atomic transitions — a reader never observes a transient terminated state during reuse cycles`() {
        // Regression trap for the multi-collection implementation this record model
        // replaced: there, addPending cleared the answered guard BEFORE inserting the
        // pending mark, so a reader could catch the instant where the call was in no
        // active set while its state entry existed — deriving isTerminated == true for
        // a call that was being resurrected. With one record per call and one
        // compute {} per transition that window cannot exist: at every point of this
        // cycle the call is answered, pending, or both.
        tracker.updateState("call-1", CallConnectionState.ACTIVE) // "ever seen" marker
        tracker.markAnswered("call-1")

        val stop = AtomicBoolean(false)
        val sawTerminated = AtomicBoolean(false)
        val reader =
            Thread {
                while (!stop.get()) {
                    if (tracker.isTerminated("call-1")) {
                        sawTerminated.set(true)
                        stop.set(true)
                    }
                }
            }
        reader.start()
        try {
            repeat(30_000) {
                if (stop.get()) return@repeat
                tracker.addPending("call-1") // clears answered + sets pending in ONE step
                tracker.markAnswered("call-1") // answered=true (pending still true)
                tracker.removePending("call-1") // answered keeps isTerminated false
            }
        } finally {
            stop.set(true)
            reader.join(5_000)
        }
        assertFalse("reader observed a half-applied transition (transient isTerminated)", sawTerminated.get())
    }
}

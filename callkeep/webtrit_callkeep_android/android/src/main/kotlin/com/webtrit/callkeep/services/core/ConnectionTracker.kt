package com.webtrit.callkeep.services.core

import com.webtrit.callkeep.PCallkeepConnection
import com.webtrit.callkeep.PCallkeepConnectionState
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallMetadata

/**
 * Read/write interface for the main-process shadow of [com.webtrit.callkeep.services.services.connection.PhoneConnectionService]
 * connection state.
 *
 * The concrete implementation is [MainProcessConnectionTracker]. After the `:callkeep_core`
 * process split (PR-9b), a broadcast-backed implementation can be substituted here without
 * touching any caller.
 */
interface ConnectionTracker {
    // -------------------------------------------------------------------------
    // Write operations
    // -------------------------------------------------------------------------

    /**
     * Register a call as pending (Telecom notified, PhoneConnection not yet created).
     * Returns true if newly inserted, false if already present.
     */
    fun addPending(callId: String): Boolean

    /**
     * Promote a pending call to a fully registered connection once the PhoneConnection exists.
     */
    fun promote(
        callId: String,
        metadata: CallMetadata,
        state: PCallkeepConnectionState,
    )

    /**
     * Mark [callId] as answered (lifecycle guard for isAnswered / checkIncomingDuplicate).
     * Does NOT stamp the connection state — ACTIVE is mirrored via [updateState].
     */
    fun markAnswered(callId: String)

    /**
     * Mirror the authoritative connection [state] for [callId]. Source of truth is the real
     * android.telecom.Connection state (PhoneConnection.onStateChanged) / the StandaloneCallService
     * transitions. Writes the state UNCONDITIONALLY (it does NOT register the call and is not gated on
     * connections membership): state may be set before [promote] and is preserved across an [addPending]
     * reset, which the cold-start "already answered" detection relies on. Touches no guard set. Ignores
     * terminal DISCONNECTED — that is owned by [markTerminated] via the cause-carrying events.
     */
    fun updateState(
        callId: String,
        state: CallConnectionState,
    )

    /**
     * Merge [metadata] into the stored record for [metadata.callId].
     * No-op if the call is not yet promoted to connections (still pending).
     * Used to propagate mid-call updates (e.g. hasVideo toggle) to the shadow
     * without going through a full promote() cycle.
     */
    fun updateMetadata(metadata: CallMetadata) {}

    /** Mark [callId] as terminated, removing it from the active connections map. */
    fun markTerminated(callId: String)

    /** Remove [callId] from the pending set without touching any other state. */
    fun removePending(callId: String)

    /** Reserve a deferred answer for [callId] before its PhoneConnection is created. */
    fun reserveAnswer(callId: String)

    /**
     * Consume and return whether a deferred answer was reserved for [callId].
     * Returns true and removes the reservation; false if none existed.
     */
    fun consumeAnswer(callId: String): Boolean

    /**
     * Drain all pending call IDs that have not yet been promoted to active connections.
     * The drained IDs are removed from tracking.
     */
    fun drainUnconnectedPendingCallIds(): Set<String>

    /** Clear all tracked state. */
    fun clear()

    // -------------------------------------------------------------------------
    // Call groups
    // -------------------------------------------------------------------------

    /**
     * Declares [callIds] as the whole membership of the group [groupId]. One group at a
     * time: whatever was grouped before and is not listed now is out. A list of one takes
     * the group apart for everyone; an empty list changes nothing.
     */
    fun declareGroup(
        groupId: String,
        callIds: List<String>,
    )

    /** Takes [callIds] out of their group; a group left with one member is no group. */
    fun releaseFromGroup(callIds: List<String>)

    fun isGrouped(callId: String): Boolean

    /** Every call sharing a group with [callId], [callId] included; empty when it is in none. */
    fun groupMembersWith(callId: String): List<String>

    /** The name of the one live group, or null while there is none. */
    fun currentGroupId(): String?

    // -------------------------------------------------------------------------
    // Callback guards (moved from ForegroundService)
    // These track which Pigeon callbacks have already been dispatched so that
    // duplicate or stale events are suppressed without per-field clear() calls.
    // -------------------------------------------------------------------------

    /**
     * Mark [callId] as directly notified via performEndCall inside tearDown().
     * Suppresses the subsequent stale async HungUp broadcast that would otherwise
     * fire performEndCall a second time on the new session's delegate.
     */
    fun markDirectNotified(callId: String)

    /**
     * Returns true and removes the mark if [callId] was directly notified.
     * Consuming the mark on first read prevents repeated suppression across sessions.
     */
    fun consumeDirectNotified(callId: String): Boolean

    /**
     * Mark [callId] as having had endCall() dispatched (HungUpCall IPC sent, or
     * performEndCall re-fired for a Telecom-terminated call). Prevents a second
     * explicit endCall() from re-firing performEndCall.
     * Returns true if newly marked, false if already present.
     */
    fun markEndCallDispatched(callId: String): Boolean

    /**
     * Record that the app ended [callId] while it was never presented in Flutter state (the
     * call==null signaling-hangup path). Used to reject a stale ghost re-presentation of the same
     * call: in a push->foreground handoff the connection-state replay can re-drive an incoming call
     * for a callId the signaling layer already hung up, arriving as a fresh reportNewIncomingCall.
     *
     * The mark keeps the time of the end: a report of [callId] the server offered after it is a new
     * attempt of the id (a blind transfer repeated to this device), one offered before it or with
     * no offer time is a ghost. A transfer-back reuses a call the app held, whose end is not marked.
     */
    fun markEndedWithoutFlutterState(callId: String)

    /**
     * Returns true if [markEndedWithoutFlutterState] was recorded for [callId]. Sticky (not removed
     * on read): a stale handshake can replay the dead incoming several times, so every
     * re-presentation must be rejected, not just the first. Cleared by a new attempt
     * ([clearEndedWithoutFlutterState]) and on tearDown via [clear].
     */
    fun wasEndedWithoutFlutterState(callId: String): Boolean

    /** When [markEndedWithoutFlutterState] was last recorded for [callId] (wall clock); null while unmarked. */
    fun endedWithoutFlutterStateAtMs(callId: String): Long?

    /** Clears the mark of [markEndedWithoutFlutterState]: the server offered [callId] again after it. */
    fun clearEndedWithoutFlutterState(callId: String)

    /**
     * Record [offerId], the server's identity of an offer, for the attempt of [callId] being
     * registered; null when the report carried none. Replaces the identity of an earlier attempt.
     */
    fun setOffer(
        callId: String,
        offerId: Long?,
    )

    /**
     * Record that the offer [callId] was last registered with ([setOffer]) is over, by the app's
     * word. Nothing changes when that attempt had no identity. Sticky like
     * [markEndedWithoutFlutterState]; cleared on tearDown via [clear].
     */
    fun markOfferEnded(callId: String)

    /** True when [offerId] is the identity of an offer of [callId] recorded by [markOfferEnded]. */
    fun isEndedOffer(
        callId: String,
        offerId: Long?,
    ): Boolean

    /** Record that the app reported [callId] itself; cleared by [markTerminated] and [clear]. */
    fun markReportedByApp(callId: String)

    /** True while the live call [callId] is one the app reported itself. */
    fun isReportedByApp(callId: String): Boolean

    // -------------------------------------------------------------------------
    // Read operations
    // -------------------------------------------------------------------------

    /** Returns true if an active connection record exists for [callId]. */
    fun exists(callId: String): Boolean

    /** Returns true if [callId] is in pending state. */
    fun isPending(callId: String): Boolean

    /**
     * Returns a snapshot of all call IDs currently in pending state
     * (registered with Telecom, PhoneConnection not yet created).
     *
     * Non-destructive — unlike [drainUnconnectedPendingCallIds], this does not remove
     * any entries. Use this for read-only checks that must account for the broadcast-lag
     * window between PhoneConnection creation in CS and the [promote] call in the tracker.
     */
    fun getPendingCallIds(): Set<String>

    /** Incoming calls registered with the backend and ringing: state RINGING, not answered. */
    fun getRingingCallIds(): Set<String>

    /** Returns true if [callId] has been marked terminated. */
    fun isTerminated(callId: String): Boolean

    /** Returns true if [callId] has been answered. */
    fun isAnswered(callId: String): Boolean

    /** Returns [CallMetadata] for [callId], or null if not tracked. */
    fun get(callId: String): CallMetadata?

    /** Returns metadata for all active (non-terminated) calls. */
    fun getAll(): List<CallMetadata>

    /** Returns the last known Pigeon connection state for [callId], or null if not tracked. */
    fun getState(callId: String): PCallkeepConnectionState?

    /**
     * Constructs a [PCallkeepConnection] for [callId] using stored metadata and state.
     * Returns null if [callId] is not currently tracked.
     */
    fun toPCallkeepConnection(callId: String): PCallkeepConnection?
}

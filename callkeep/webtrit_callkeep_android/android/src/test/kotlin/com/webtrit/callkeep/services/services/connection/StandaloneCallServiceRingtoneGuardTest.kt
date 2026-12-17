package com.webtrit.callkeep.services.services.connection

import android.os.Build
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Unit tests for [StandaloneCallService.hasOtherRingingCall], the single decision used both by the
 * ringtone-stop guard (keep the shared ringtone for a still-ringing call when another call ends)
 * and by the answer-path call-waiting promotion.
 *
 * The predicate is fed [StandaloneCallService.ringingIncomingCallIds] (NOT the full call map): an
 * outgoing/dialing call is absent from that set, so it never keeps the ringtone alive.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class StandaloneCallServiceRingtoneGuardTest {
    private data class Case(
        val name: String,
        val ringing: Set<String>,
        val answered: Set<String>,
        val excluding: String,
        val expected: Boolean,
    )

    @Test
    fun `another call counts only when it is ringing and not answered`() {
        val cases =
            listOf(
                // A ends while C still rings: keep the tone.
                Case("second incoming still ringing", setOf("A", "C"), emptySet(), "A", true),
                // The last ringing call ends (an outgoing dialing call is not in the ringing set).
                Case("last ringing call ends", setOf("A"), emptySet(), "A", false),
                // A ends; C is already answered: nothing else rings.
                Case("only other call answered", setOf("A", "C"), setOf("C"), "A", false),
                // A ends; B answered, C still ringing: keep the tone.
                Case("ringing call beside an answered one", setOf("A", "B", "C"), setOf("B"), "A", true),
                // Answer path: A was just answered, C still rings -> promote C to call-waiting.
                Case("answer path with another ringing", setOf("A", "C"), setOf("A"), "A", true),
                // Answer path: A answered, nothing else rings -> no call-waiting tone.
                Case("answer path alone", setOf("A"), setOf("A"), "A", false),
            )

        for (case in cases) {
            assertEquals(
                case.name,
                case.expected,
                StandaloneCallService.hasOtherRingingCall(
                    ringingCallIds = case.ringing,
                    answeredCallIds = case.answered,
                    excludingCallId = case.excluding,
                ),
            )
        }
    }
}

package com.webtrit.callkeep.models

import android.os.Build
import android.os.Bundle
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class FailureMetadataTest {
    // OutgoingFailureType has a single entry, so a round-trip cannot show the type is written;
    // what is checked is that a stored name this build does not know, or none at all, is read
    // without throwing.
    @Test
    fun `an unknown or missing failure type falls back to UNENTITLED`() {
        val unknown = Bundle().apply { putString("FAILURE_OUTGOING_TYPE", "FUTURE_TYPE") }

        assertEquals(OutgoingFailureType.UNENTITLED, FailureMetadata.fromBundle(unknown).outgoingFailureType)
        assertEquals(OutgoingFailureType.UNENTITLED, FailureMetadata.fromBundle(Bundle()).outgoingFailureType)
    }
}

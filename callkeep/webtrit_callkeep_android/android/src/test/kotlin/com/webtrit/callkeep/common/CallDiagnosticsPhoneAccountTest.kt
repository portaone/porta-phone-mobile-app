package com.webtrit.callkeep.common

import android.os.Build
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * Whether the app's phone account is registered, as the diagnostic report and the set-up log
 * state it.
 *
 * The report used to read the account itself, which from Android 12 needs a permission the app
 * does not hold: the read threw and every report said "not registered". The answer now comes
 * from the list of the app's own accounts, which exists from Android 13.
 *
 * Robolectric has no shadow for that list, so the "registered" and "not registered" answers
 * are only seen on a device; what is fixed here is that where the list does not exist the
 * answer is "unknown", not "no". Every level below 33 takes the same early return, so the test
 * runs on API 24, a level other tests of this module start a sandbox for anyway.
 */
@RunWith(RobolectricTestRunner::class)
class CallDiagnosticsPhoneAccountTest {
    @Test
    @Config(sdk = [Build.VERSION_CODES.N])
    fun `below Android 13 the answer is unknown, not no`() {
        assertEquals(null, CallDiagnostics.isPhoneAccountRegistered(RuntimeEnvironment.getApplication()))
    }
}

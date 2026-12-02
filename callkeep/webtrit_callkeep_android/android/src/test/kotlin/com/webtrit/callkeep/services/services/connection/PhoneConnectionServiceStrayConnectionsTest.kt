package com.webtrit.callkeep.services.services.connection

import android.content.Intent
import android.os.Build
import android.telecom.Connection
import com.webtrit.callkeep.common.CallDataConst
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.broadcaster.CallCommandEvent
import com.webtrit.callkeep.services.broadcaster.CallLifecycleEvent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/**
 * Before the app places an outgoing call it asks this process to hang up the connections it
 * does not hold, naming the ones it does.
 *
 * A connection the app lost track of - its process died and came back while this one kept the
 * call - makes Telecom answer the next outgoing call with a dialog of its own, and the app
 * sees only a start that timed out. Which connections are live is known here alone.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class PhoneConnectionServiceStrayConnectionsTest {
    private lateinit var service: PhoneConnectionService
    private lateinit var calls: Map<String, PhoneConnection>

    @Before
    fun setUp() {
        ConnectionManager.instance = ConnectionManager()
        service = Robolectric.buildService(PhoneConnectionService::class.java).create().get()
        calls =
            listOf("answered", "dialing", "held-by-the-app").associateWith { id ->
                PhoneConnection(service, { _, _ -> }, CallMetadata(callId = id), {}, ConnectionManager.instance.callGroup).also {
                    if (id == "dialing") it.setDialing() else it.setActive()
                    ConnectionManager.instance.addConnection(id, it)
                }
            }
    }

    /** The app is about to place [starting] and holds the calls in [keep]. */
    private fun release(
        vararg keep: String,
        starting: String = "new",
    ) {
        service.onStartCommand(
            Intent(service, PhoneConnectionService::class.java).apply {
                action = ServiceAction.ReleaseStrayConnections.action
                putExtra(CallDataConst.CALL_IDS, keep)
                putExtra(CallDataConst.CALL_ID, starting)
            },
            0,
            1,
        )
    }

    private fun sent(event: String): List<Intent> = shadowOf(service.application).broadcastIntents.filter { it.action == event }

    private fun live(): Set<String> = calls.filterValues { it.state != Connection.STATE_DISCONNECTED }.keys

    private fun replies(): Int = sent(CallCommandEvent.StrayConnectionsReleased.name).size

    @Test
    fun `a connection the app does not hold is hung up, whatever its state`() {
        release("held-by-the-app")

        assertEquals(setOf("held-by-the-app"), live())
    }

    @Test
    fun `with no call named, every connection is hung up`() {
        release()

        assertTrue(live().isEmpty())
    }

    @Test
    fun `the calls the app holds are left alone`() {
        release("answered", "dialing", "held-by-the-app")

        assertEquals(calls.keys, live())
    }

    @Test
    fun `the app is told when it is done, also when there was nothing to hang up`() {
        release("answered", "dialing", "held-by-the-app")
        assertEquals(1, replies())

        release()
        assertEquals(2, replies())
    }

    // After its own restart the app brings back a call the server still has, under the id it
    // had, and this process may still hold the connection of that call.
    @Test
    fun `the connection of the call being started is the call, not a stray`() {
        release(starting = "answered")

        assertEquals(setOf("answered"), live())
    }

    @Test
    fun `a call that is already here is announced as ongoing, and no release is reported`() {
        release(starting = "answered")

        val announced = sent(CallLifecycleEvent.OngoingCall.name)
        assertEquals(1, announced.size)
        assertEquals("answered", CallMetadata.fromBundle(announced.single().extras!!).callId)
        assertEquals("the app must not go on to place the call", 0, replies())
    }

    @Test
    fun `a call that is already here is reported in the state it is in`() {
        release(starting = "answered")

        val states = sent(CallLifecycleEvent.ConnectionStateChanged.name).map { CallMetadata.fromBundle(it.extras!!) }
        assertEquals(listOf("answered" to CallConnectionState.ACTIVE), states.map { it.callId to it.connectionState })
    }

    @Test
    fun `a command with no list of calls at all is read as none to keep`() {
        service.onStartCommand(
            Intent(service, PhoneConnectionService::class.java).apply { action = ServiceAction.ReleaseStrayConnections.action },
            0,
            1,
        )

        assertTrue(live().isEmpty())
        assertEquals(1, replies())
    }
}

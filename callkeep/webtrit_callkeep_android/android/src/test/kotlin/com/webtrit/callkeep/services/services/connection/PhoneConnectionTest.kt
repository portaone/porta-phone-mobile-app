package com.webtrit.callkeep.services.services.connection

import android.content.Context
import android.os.Build
import android.os.ParcelUuid
import android.telecom.CallEndpoint
import android.telecom.Connection
import android.telecom.DisconnectCause
import com.webtrit.callkeep.managers.AudioManager
import com.webtrit.callkeep.models.CallMetadata
import com.webtrit.callkeep.services.services.connection.models.PerformDispatchHandle
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.clearInvocations
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.spy
import org.mockito.Mockito.verify
import org.mockito.Mockito.verifyNoInteractions
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.util.UUID

/**
 * Behavior Tests for [PhoneConnection].
 *
 * Verifies the business logic of the connection service, specifically:
 * 1. Interaction with [CallMetadata] configuration (speakerOnVideo).
 * 2. Execution of enforcement logic (enforceVideoSpeakerLogic).
 * 3. Interactions with system components (simulated via Spy).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class PhoneConnectionTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val dispatcher: PerformDispatchHandle = mock()
    private val onDisconnect: (PhoneConnection) -> Unit = mock()

    /**
     * Helper to create a Spy object around a real PhoneConnection.
     * Allows verification of method calls like `toggleSpeaker` while running real logic.
     */
    private fun createConnection(metadata: CallMetadata): PhoneConnection {
        val realConnection = PhoneConnection(context, dispatcher, metadata, onDisconnect, TelecomCallGroup { emptyList() })
        return spy(realConnection)
    }

    /**
     * Helper to create a PhoneConnection with a mock [AudioManager] injected.
     */
    private fun createConnectionWithAudioManager(
        metadata: CallMetadata,
        audioManager: AudioManager,
    ): PhoneConnection = PhoneConnection(context, dispatcher, metadata, onDisconnect, TelecomCallGroup { emptyList() }, audioManager = audioManager)

    @Test
    fun `late incoming UI callback cannot restart a disconnected call ringtone`() {
        val audio: AudioManager = mock()
        val connection = createConnectionWithAudioManager(CallMetadata(callId = "ended-before-ui"), audio)
        connection.setDisconnected(DisconnectCause(DisconnectCause.LOCAL))
        clearInvocations(audio)

        connection.onShowIncomingCallUi()

        verifyNoInteractions(audio)
    }

    /**
     * Helper to populate [PhoneConnection.availableCallEndpoints] so the
     * enforcement logic doesn't exit early on API 34+.
     */
    private fun simulateEndpoints(connection: PhoneConnection) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // Create dummy endpoints (Speaker and Earpiece)
            val earpiece =
                CallEndpoint(
                    "Earpiece",
                    CallEndpoint.TYPE_EARPIECE,
                    ParcelUuid(UUID.randomUUID()),
                )
            val speaker =
                CallEndpoint(
                    "Speaker",
                    CallEndpoint.TYPE_SPEAKER,
                    ParcelUuid(UUID.randomUUID()),
                )

            // Push them to the connection
            connection.onAvailableCallEndpointsChanged(listOf(earpiece, speaker))
        }
    }

    /**
     * Scenario: Default or explicitly enabled configuration.
     * `speakerOnVideo = null` (system default, treated as true) or `true`: when upgrading to
     * Video, the speaker MUST be enabled.
     */
    @Test
    fun `updateData with Video TRUE and Config NULL or TRUE enforces speaker`() {
        for (speakerOnVideo in listOf(null, true)) {
            // Start with audio-only call
            val callId = "test-speaker-$speakerOnVideo"
            val connection = createConnection(CallMetadata(callId = callId, hasVideo = false))

            // Provide endpoints so the logic proceeds
            simulateEndpoints(connection)

            connection.updateData(CallMetadata(callId = callId, hasVideo = true, speakerOnVideo = speakerOnVideo))

            verify(connection).toggleSpeaker(true)
        }
    }

    /**
     * Scenario: Explicit Disable.
     * Metadata has `speakerOnVideo = false`.
     * When upgrading to Video, the speaker MUST NOT be enabled, respecting the configuration.
     */
    @Test
    fun `updateData with Video TRUE and Config FALSE ignores speaker`() {
        // Start with audio call, Explicitly DISABLE speaker config
        val initial =
            CallMetadata(
                callId = "test-disabled",
                hasVideo = false,
                speakerOnVideo = false,
            )
        val connection = createConnection(initial)
        simulateEndpoints(connection)

        // Update to VIDEO. Config remains FALSE (preserved via merge logic).
        val update = CallMetadata(callId = "test-disabled", hasVideo = true)

        connection.updateData(update)

        verify(connection, never()).toggleSpeaker(true)
    }

    /**
     * Scenario: Non-Video Update.
     * Updating metadata without enabling video (e.g., name change)
     * should NOT trigger speaker logic.
     */
    @Test
    fun `updateData with Video FALSE ignores speaker`() {
        val initial = CallMetadata(callId = "test-audio", hasVideo = false)
        val connection = createConnection(initial)
        simulateEndpoints(connection)

        // Update just name, Video remains false.
        val update = CallMetadata(callId = "test-audio", displayName = "New Name")

        connection.updateData(update)

        verify(connection, never()).toggleSpeaker(true)
    }

    /**
     * Scenario: Video Disabled.
     * User turns OFF video during a call.
     * Logic should NOT enforce speaker (usually we do not auto-switch to earpiece, but we definitely don't force speaker).
     */
    @Test
    fun `updateData turning Video OFF does not enforce speaker`() {
        // Start with Video call
        val initial = CallMetadata(callId = "test-off", hasVideo = true)
        val connection = createConnection(initial)
        simulateEndpoints(connection)

        // Reset spy so we don't count the initial setup (if any)
        org.mockito.Mockito.clearInvocations(connection)

        // Update: Turn Video OFF
        val update = CallMetadata(callId = "test-off", hasVideo = false)

        connection.updateData(update)

        verify(connection, never()).toggleSpeaker(true)
    }

    // -------------------------------------------------------------------------
    // onSilence
    // -------------------------------------------------------------------------

    /**
     * When Telecom sends a silence request (volume key pressed during RINGING), both the
     * ringtone and the call-waiting tone must stop. The call stays in RINGING state - only
     * audio stops.
     */
    @Test
    fun `onSilence stops the ringtone and the call-waiting tone`() {
        val mockAudioManager = mock(AudioManager::class.java)
        val connection =
            createConnectionWithAudioManager(
                metadata = CallMetadata(callId = "test-silence"),
                audioManager = mockAudioManager,
            )

        connection.onSilence()

        verify(mockAudioManager).stopRingtone()
        verify(mockAudioManager).stopCallWaitingTone()
    }

    /**
     * A connection must tell Telecom it can be held NOW, not merely that it supports being held.
     *
     * `CallsManager.canHold` passes a ConnectionService call only on CAPABILITY_HOLD; with
     * CAPABILITY_SUPPORT_HOLD alone Telecom takes the same-source branch of
     * `holdActiveCallForNewCall`, which disconnects this application's held call instead of
     * swapping the two - a call the user never ended, measured on a device. Robolectric does not
     * run that arbitration, so the guard is the declaration itself.
     */
    @Test
    fun `a connection declares that it can be held right now`() {
        val connection = createConnection(CallMetadata(callId = "test-hold-capability"))

        assertTrue(
            "Without CAPABILITY_HOLD Telecom disconnects the held call instead of swapping",
            connection.connectionCapabilities and Connection.CAPABILITY_HOLD == Connection.CAPABILITY_HOLD,
        )
        assertTrue(
            "CAPABILITY_SUPPORT_HOLD stays: the two answer different questions",
            connection.connectionCapabilities and Connection.CAPABILITY_SUPPORT_HOLD == Connection.CAPABILITY_SUPPORT_HOLD,
        )
    }
}

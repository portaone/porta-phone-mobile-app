package com.webtrit.callkeep.notifications

import android.app.Notification
import android.content.Context
import android.os.Build
import androidx.test.core.app.ApplicationProvider
import com.webtrit.callkeep.NotificationTextsApi
import com.webtrit.callkeep.PNotificationTexts
import com.webtrit.callkeep.common.ContextHolder
import com.webtrit.callkeep.models.CallConnectionState
import com.webtrit.callkeep.models.CallMetadata
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The texts of the call notifications come from the app, in the language the app shows; until the
 * app gives them the plugin's English resources stand in. A description puts the caller's name
 * where the app's text marks it.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class NotificationTextTest {
    // ContextHolder keeps the first test's context for the whole JVM and the builders read through
    // it, so the texts are stored and read through that one too.
    private val app get() = ContextHolder.context

    private fun texts(
        incomingCallDescription: String = "Chamada de {callerName}",
        answerButton: String = "Atender",
    ) = PNotificationTexts(
        incomingCallTitle = "Chamada recebida",
        incomingCallDescription = incomingCallDescription,
        incomingVideoCallTitle = "Videochamada recebida",
        incomingVideoCallDescription = "Videochamada de {callerName}",
        answerButton = answerButton,
        declineButton = "Recusar",
        hangUpButton = "Desligar",
        unknownCaller = "Desconhecido",
        outgoingCallTitle = "Chamada efetuada",
        activeCallTitle = "Chamada ativa",
        activeCallsTitle = "Chamadas ativas",
        queuedCallTitle = "Chamada em espera",
        queuedCallDescription = "{callerName} aguarda",
        declineRingingButton = "Recusar atual",
        screenShareTitle = "Compartilhando a tela",
        screenShareDescription = "O outro lado ve a sua tela",
        screenShareStopButton = "Parar",
    )

    private fun call(state: CallConnectionState? = null) = CallMetadata(callId = "a", displayName = "Ana", connectionState = state)

    @Before
    fun setUp() {
        ContextHolder.init(ApplicationProvider.getApplicationContext<Context>())
    }

    // The stored texts outlive the test in that shared context; the other tests expect the English
    // resources.
    @After
    fun tearDown() {
        app
            .getSharedPreferences("COMMON_PREFERENCES", Context.MODE_PRIVATE)
            .edit()
            .clear()
            .commit()
    }

    @Test
    fun `before the app gives texts the English resources stand in`() {
        assertEquals("Incoming call", NotificationText.INCOMING_CALL_TITLE.get(app))
        assertEquals("You have an incoming call from Ana", NotificationText.INCOMING_CALL_DESCRIPTION.get(app, "Ana"))
    }

    @Test
    fun `the texts the app gives are used`() {
        NotificationTextsApi(app).setNotificationTexts(texts())

        assertEquals("Chamada recebida", NotificationText.INCOMING_CALL_TITLE.get(app))
        assertEquals("Atender", NotificationText.ANSWER_BUTTON.get(app))
        assertEquals("Parar", NotificationText.SCREEN_SHARE_STOP_BUTTON.get(app))
    }

    @Test
    fun `a description carries the caller's name where the marker stands`() {
        NotificationTextsApi(app).setNotificationTexts(texts())

        assertEquals("Chamada de Ana", NotificationText.INCOMING_CALL_DESCRIPTION.get(app, "Ana"))
        assertEquals("Ana aguarda", NotificationText.QUEUED_CALL_DESCRIPTION.get(app, "Ana"))
    }

    @Test
    fun `a percent sign in a text is not read as a format`() {
        NotificationTextsApi(app).setNotificationTexts(texts(incomingCallDescription = "100% {callerName} %s"))

        assertEquals("100% Ana %s", NotificationText.INCOMING_CALL_DESCRIPTION.get(app, "Ana"))
    }

    @Test
    fun `new texts replace the ones given before`() {
        NotificationTextsApi(app).setNotificationTexts(texts(answerButton = "Atender"))
        NotificationTextsApi(app).setNotificationTexts(texts(answerButton = "Rispondi"))

        assertEquals("Rispondi", NotificationText.ANSWER_BUTTON.get(app))
    }

    @Test
    fun `the built notifications show the app's texts`() {
        NotificationTextsApi(app).setNotificationTexts(texts())

        val active =
            ActiveCallNotificationBuilder()
                .apply { setCallsMetaData(listOf(call(CallConnectionState.ACTIVE))) }
                .build()
        val screenShare = ScreenShareNotificationBuilder().build()

        assertEquals("Chamada ativa", active.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals(
            "Desligar",
            active.actions
                .single()
                .title
                .toString(),
        )
        assertEquals("Compartilhando a tela", screenShare.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals(
            "Parar",
            screenShare.actions
                .single()
                .title
                .toString(),
        )
    }
}

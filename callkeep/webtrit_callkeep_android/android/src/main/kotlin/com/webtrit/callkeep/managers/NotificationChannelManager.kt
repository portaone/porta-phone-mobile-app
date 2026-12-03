package com.webtrit.callkeep.managers

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import com.webtrit.callkeep.R

/**
 * Singleton that manages the creation and registration of notification channels.
 */
object NotificationChannelManager {
    // Constants for notification channel IDs
    const val INCOMING_CALL_NOTIFICATION_CHANNEL_ID = "INCOMING_CALL_NOTIFICATION_CHANNEL_ID"
    const val FOREGROUND_CALL_NOTIFICATION_CHANNEL_ID = "FOREGROUND_CALL_NOTIFICATION_CHANNEL_ID"
    const val ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID = "ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL"

    // A call waiting in callkeep's queue while another incoming call rings. Low importance: it
    // never heads up over the ringing call or an open app, and the ringing call has the sound.
    const val QUEUED_CALL_NOTIFICATION_CHANNEL_ID = "QUEUED_CALL_NOTIFICATION_CHANNEL"

    // The screen of the phone shown to the other side of a call. Low importance: it is the
    // person's own action, said once and kept in the shade with its Stop.
    const val SCREEN_SHARE_NOTIFICATION_CHANNEL_ID = "SCREEN_SHARE_NOTIFICATION_CHANNEL"

    // The incoming-call channel of a watch. Wear OS supports no full-screen intent and puts a
    // notification up as a call card only when it is noisy, while the phone's incoming-call
    // channel is silent because the app rings its own tone. This channel carries a sound that
    // plays nothing, so the watch shows the card and the app still rings as on a phone: its
    // ringtone, its vibration, the call-waiting tone and silencing stay the app's. A channel's
    // sound cannot change once it exists, hence a channel of its own.
    const val INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID = "INCOMING_CALL_WATCH_CARD_CHANNEL"

    /** Whether the incoming call needs the watch's channel: a watch with channels (API 26+). */
    fun usesWatchCallCard(context: Context): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_WATCH)

    /**
     * The insistent flag of a ringing incoming-call notification on this device. A phone's
     * notification is insistent; a watch's is not: its channel's silent sound plays once to bring
     * the card up, and a looping one would hold the audio focus against other media.
     */
    fun ringingFlags(context: Context): Int = if (usesWatchCallCard(context)) 0 else Notification.FLAG_INSISTENT

    /** The channel of the incoming-call notification on this device. */
    fun incomingCallChannelId(context: Context): String = if (usesWatchCallCard(context)) INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID else INCOMING_CALL_NOTIFICATION_CHANNEL_ID

    /**
     * What each channel is worth, in one place.
     *
     * Registration reads it, and so does the pre-O path below, which has to say the same thing
     * on the notification itself. Kept as a table rather than repeated at both ends because the
     * two would otherwise drift silently: lowering a channel's importance would leave the older
     * releases loud, and a channel added without a row here would quietly come out as the least
     * important thing on the device.
     */
    private val channelImportance =
        mapOf(
            INCOMING_CALL_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_HIGH,
            INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_HIGH,
            ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_LOW,
            FOREGROUND_CALL_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_LOW,
            QUEUED_CALL_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_LOW,
            SCREEN_SHARE_NOTIFICATION_CHANNEL_ID to NotificationManager.IMPORTANCE_LOW,
        )

    /** Channels that carry no tone of their own, because the app plays one. */
    private val silentChannels = setOf(INCOMING_CALL_NOTIFICATION_CHANNEL_ID)

    /**
     * A notification builder bound to [channelId] on every supported API level.
     *
     * Channels arrived in API 26, and so did the two-argument [Notification.Builder]
     * constructor that names one. Below that only `Notification.Builder(Context)` exists, so
     * calling the channel constructor unconditionally is a `NoSuchMethodError` on API 24-25 -
     * thrown for every notification this plugin posts, which on the standalone path means an
     * incoming call that never appears.
     *
     * It lives here rather than among the generic extensions because what it does is degrade a
     * channel, and the channels are declared just above: with nothing to read the channel from,
     * its importance has to travel on the notification as a priority and its silence has to be
     * said again.
     *
     * What the degradation does not reproduce is the peek. On API 26+ an `IMPORTANCE_HIGH`
     * channel heads up whether or not it makes a sound; below O the platform peeks only for a
     * notification that is noisy or carries a full-screen intent, and the incoming-call channel
     * is deliberately silent so the app can ring its own tone. The incoming call therefore
     * heads up on API 24-25 through its full-screen intent, which is set whenever the in-app
     * setting allows it - and with that setting off it will sit in the shade instead of taking
     * the screen. Worth confirming on a device before the floor drops.
     */
    @Suppress("DEPRECATION")
    fun notificationBuilder(
        context: Context,
        channelId: String,
    ): Notification.Builder {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return Notification.Builder(context, channelId)
        }
        return Notification.Builder(context).apply {
            setPriority(legacyPriorityOf(channelId))
            if (channelId in silentChannels) {
                setSound(null)
                setDefaults(0)
            }
        }
    }

    /** The pre-O priority that stands for a channel's importance. */
    @Suppress("DEPRECATION")
    private fun legacyPriorityOf(channelId: String): Int =
        when (channelImportance[channelId] ?: NotificationManager.IMPORTANCE_DEFAULT) {
            NotificationManager.IMPORTANCE_MAX -> Notification.PRIORITY_MAX
            NotificationManager.IMPORTANCE_HIGH -> Notification.PRIORITY_HIGH
            NotificationManager.IMPORTANCE_LOW -> Notification.PRIORITY_LOW
            NotificationManager.IMPORTANCE_MIN -> Notification.PRIORITY_MIN
            else -> Notification.PRIORITY_DEFAULT
        }

    /**
     * Registers all necessary notification channels.
     *
     * This method calls the individual methods to register channels for active calls,
     * incoming calls, missed calls, and foreground calls.
     *
     * @param context The context used to access system services and resources.
     */
    private fun importanceOf(channelId: String): Int = requireNotNull(channelImportance[channelId]) { "no importance declared for channel $channelId" }

    fun registerNotificationChannels(context: Context) {
        NotificationManagerCompat.from(context).deleteNotificationChannel("NOTIFICATION_ACTIVE_CALL_CHANNEL_ID")
        registerActiveCallChannel(context)
        registerIncomingCallChannel(context)
        registerForegroundCallChannel(context)
        registerQueuedCallChannel(context)
        registerScreenShareChannel(context)
    }

    /** Registers the channel of the notification shown while the screen is shared in a call. */
    private fun registerScreenShareChannel(context: Context) {
        registerNotificationChannel(
            context,
            channelId = SCREEN_SHARE_NOTIFICATION_CHANNEL_ID,
            title = context.getString(R.string.screen_share_channel_title),
            description = context.getString(R.string.screen_share_channel_description),
            importance = importanceOf(SCREEN_SHARE_NOTIFICATION_CHANNEL_ID),
        )
    }

    /** Registers the channel for calls waiting in the queue while another incoming call rings. */
    private fun registerQueuedCallChannel(context: Context) {
        registerNotificationChannel(
            context,
            channelId = QUEUED_CALL_NOTIFICATION_CHANNEL_ID,
            title = context.getString(R.string.push_notification_queued_call_channel_title),
            description = context.getString(R.string.push_notification_queued_call_channel_description),
            importance = importanceOf(QUEUED_CALL_NOTIFICATION_CHANNEL_ID),
        )
    }

    /**
     * Registers the notification channel for active calls.
     *
     * This channel is used for notifications related to ongoing calls.
     *
     * @param context The context used to access system services and resources.
     */
    private fun registerActiveCallChannel(context: Context) {
        registerNotificationChannel(
            context,
            channelId = ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID,
            title = context.getString(R.string.push_notification_active_call_channel_title),
            description = context.getString(R.string.push_notification_active_call_channel_description),
            importance = importanceOf(ACTIVE_CALL_SERVICE_NOTIFICATION_CHANNEL_ID),
        )
    }

    /**
     * Registers the notification channel for incoming calls.
     *
     * This channel is used for notifications related to incoming calls with a high priority.
     *
     * @param context The context used to access system services and resources.
     */
    private fun registerIncomingCallChannel(context: Context) {
        if (usesWatchCallCard(context)) {
            // One incoming-call channel in the watch's settings, not two alike; a person who
            // had turned the old one off keeps the new one off.
            val manager = NotificationManagerCompat.from(context)
            val blocked = manager.getNotificationChannel(INCOMING_CALL_NOTIFICATION_CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
            manager.deleteNotificationChannel(INCOMING_CALL_NOTIFICATION_CHANNEL_ID)
            registerWatchIncomingCallChannel(context, blocked)
            return
        }
        registerNotificationChannel(
            context,
            channelId = INCOMING_CALL_NOTIFICATION_CHANNEL_ID,
            title = context.getString(R.string.push_notification_incoming_call_channel_title),
            description = context.getString(R.string.push_notification_incoming_call_channel_description),
            importance = importanceOf(INCOMING_CALL_NOTIFICATION_CHANNEL_ID),
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC,
            customSound = INCOMING_CALL_NOTIFICATION_CHANNEL_ID in silentChannels,
            showBadge = true,
        )
    }

    /**
     * Registers the incoming-call channel of a watch: a sound that plays nothing, no vibration.
     *
     * The sound only makes the notification noisy, which is what Wear OS asks before it shows the
     * call card; the app still plays the ringtone. `res/raw/callkeep_watch_card_silence.wav` is
     * 0.2 s of silence. It is named by resource name because the channel keeps this URI for as
     * long as it exists, so the file keeps its name in every release. docs/notifications.md,
     * "The watch's call card", has the measurements and the system-ringtone variant tried first.
     */
    private fun registerWatchIncomingCallChannel(
        context: Context,
        blocked: Boolean = false,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // By name, not by id: a resource id moves whenever the app's resources change.
        val silence = Uri.parse("android.resource://${context.packageName}/raw/callkeep_watch_card_silence")
        val channel =
            NotificationChannel(
                INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID,
                context.getString(R.string.push_notification_incoming_call_channel_title),
                if (blocked) NotificationManager.IMPORTANCE_NONE else importanceOf(INCOMING_CALL_WATCH_NOTIFICATION_CHANNEL_ID),
            ).apply {
                description = context.getString(R.string.push_notification_incoming_call_channel_description)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setShowBadge(true)
                setSound(
                    silence,
                    AudioAttributes
                        .Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(false)
            }
        NotificationManagerCompat.from(context).createNotificationChannel(channel)
    }

    /**
     * Registers the notification channel for foreground calls.
     *
     * This channel is used for notifications related to calls running in the foreground.
     *
     * @param context The context used to access system services and resources.
     */
    private fun registerForegroundCallChannel(context: Context) {
        registerNotificationChannel(
            context,
            channelId = FOREGROUND_CALL_NOTIFICATION_CHANNEL_ID,
            title = context.getString(R.string.push_notification_foreground_call_service_title),
            description = context.getString(R.string.push_notification_foreground_call_service_description),
            importance = importanceOf(FOREGROUND_CALL_NOTIFICATION_CHANNEL_ID),
        )
    }

    /**
     * Registers a notification channel with the provided parameters.
     *
     * @param channelId The ID of the notification channel.
     * @param title The title of the notification channel.
     * @param description A brief description of the notification channel's purpose.
     * @param importance The importance level of the notification channel.
     * @param showBadge Whether the channel should show a badge (default is true).
     * @param customSound Whether the channel should use a custom sound (default is false).
     * @param lockscreenVisibility The visibility of the notification on the lockscreen (default is public).
     */
    private fun registerNotificationChannel(
        context: Context,
        channelId: String,
        title: String,
        description: String,
        importance: Int,
        showBadge: Boolean = true,
        customSound: Boolean = false,
        lockscreenVisibility: Int = Notification.VISIBILITY_PUBLIC,
    ) {
        // NotificationChannel is an API 26 class, so merely constructing one throws
        // NoClassDefFoundError below that - in Service.onCreate, before a single notification is
        // built. NotificationManagerCompat.createNotificationChannel already no-ops on old
        // releases; the object has to be skipped too, and there is nothing to register anyway,
        // because what a channel would have carried travels on the notification instead.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val notificationChannel =
            NotificationChannel(
                channelId,
                title,
                importance,
            ).apply {
                this.description = description
                this.lockscreenVisibility = lockscreenVisibility
                setShowBadge(showBadge)
                if (customSound) setSound(null, null)
            }
        NotificationManagerCompat
            .from(context)
            .createNotificationChannel(notificationChannel)
    }
}

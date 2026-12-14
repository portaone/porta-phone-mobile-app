package com.webtrit.callkeep.common

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.net.Uri

/**
 * Serves the app's Flutter assets straight from the installed APK as `content://` URIs, for the
 * media stack: [com.webtrit.callkeep.managers.AudioManager] plays the ringtone through
 * [android.media.RingtoneManager] and the ringback through [android.media.MediaPlayer] from
 * [uriFor].
 *
 * Nothing is copied, so the sound that plays is always the one the installed build carries; a copy
 * kept in the cache directory used to outlive an update that replaced the file under the same name.
 *
 * The asset is opened with [android.content.res.AssetManager.openFd], which works only for files
 * the APK stores uncompressed; the Android build stores mp3 so, and the sounds the app passes are
 * its own bundled mp3 files (a brand ringtone from the configurator is accepted only as MP3).
 *
 * Declared in the plugin manifest, not exported: only the app's processes open it, the main one
 * and `:callkeep_core`, where the ringtone of a Telecom call plays.
 */
class FlutterAssetProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun openAssetFile(
        uri: Uri,
        mode: String,
    ): AssetFileDescriptor = requireNotNull(context).assets.openFd("$FLUTTER_ASSETS_DIR/${uri.path.orEmpty().trimStart('/')}")

    override fun getType(uri: Uri): String? =
        when (uri.lastPathSegment?.substringAfterLast('.', "")?.lowercase()) {
            "mp3" -> "audio/mpeg"
            "ogg" -> "audio/ogg"
            "wav" -> "audio/wav"
            "m4a" -> "audio/mp4"
            else -> null
        }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? = null

    override fun insert(
        uri: Uri,
        values: ContentValues?,
    ): Uri? = null

    override fun delete(
        uri: Uri,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    companion object {
        /**
         * The directory the Flutter tool bundles assets into inside the APK; every name passed to
         * [android.content.res.AssetManager] starts with it.
         */
        private const val FLUTTER_ASSETS_DIR = "flutter_assets"

        /** `<application id>.callkeep.assets`, as the manifest declares it. */
        fun authority(context: Context): String = "${context.packageName}.callkeep.assets"

        /**
         * The `content://` URI of the Flutter asset [asset] (its key, such as
         * `assets/ringtones/incoming-call-1.mp3`).
         */
        fun uriFor(
            context: Context,
            asset: String,
        ): Uri =
            Uri
                .Builder()
                .scheme("content")
                .authority(authority(context))
                .path(asset)
                .build()
    }
}

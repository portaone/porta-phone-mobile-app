package com.webtrit.callkeep.common

import android.content.Context
import android.content.pm.ProviderInfo
import android.net.Uri
import android.os.Build
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE])
class FlutterAssetProviderTest {
    private lateinit var ctx: Context

    @Before
    fun setUp() {
        ctx = RuntimeEnvironment.getApplication()
        val info = ProviderInfo().apply { authority = FlutterAssetProvider.authority(ctx) }
        Robolectric.buildContentProvider(FlutterAssetProvider::class.java).create(info)
    }

    @Test
    fun `uriFor names the asset under the app's provider authority`() {
        val uri = FlutterAssetProvider.uriFor(ctx, RINGTONE)

        assertEquals("content://${ctx.packageName}.callkeep.assets/$RINGTONE", uri.toString())
    }

    @Test
    fun `the uri reads the bytes the APK carries for the asset`() {
        val uri = FlutterAssetProvider.uriFor(ctx, RINGTONE)

        val bytes = ctx.contentResolver.openAssetFileDescriptor(uri, "r")!!.use { it.createInputStream().readBytes() }

        val expected = ctx.assets.open("flutter_assets/$RINGTONE").use { it.readBytes() }
        assertArrayEquals(expected, bytes)
    }

    @Test
    fun `a copy an earlier build left in the cache directory is not what plays`() {
        File(ctx.cacheDir, "test-ring.mp3").writeBytes("stale ringtone of an earlier build".toByteArray())

        val uri = FlutterAssetProvider.uriFor(ctx, RINGTONE)
        val bytes = ctx.contentResolver.openAssetFileDescriptor(uri, "r")!!.use { it.createInputStream().readBytes() }

        assertEquals("content", uri.scheme)
        assertArrayEquals(ctx.assets.open("flutter_assets/$RINGTONE").use { it.readBytes() }, bytes)
    }

    @Test
    fun `the provider types audio by its extension`() {
        val provider = FlutterAssetProvider()

        assertEquals("audio/mpeg", provider.getType(Uri.parse("content://x/a/b.MP3")))
        assertEquals("audio/ogg", provider.getType(Uri.parse("content://x/a/b.ogg")))
        assertEquals(null, provider.getType(Uri.parse("content://x/a/b.json")))
    }

    private companion object {
        const val RINGTONE = "assets/ringtones/test-ring.mp3"
    }
}

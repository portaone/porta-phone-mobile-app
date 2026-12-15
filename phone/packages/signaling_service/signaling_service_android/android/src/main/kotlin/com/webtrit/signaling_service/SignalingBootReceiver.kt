package com.webtrit.signaling_service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.annotation.Keep

/// Starts [SignalingForegroundService] after the phone boots or the app is updated, when the
/// persistent connection was in use - that is, when its connection settings are stored. They
/// are cleared on logout and when the app leaves persistent mode (stopService), so a stored
/// set means the user wants the listener running. Without this the listener stays down after
/// a reboot until the user opens the app, and incoming calls that need it are missed.
///
/// Android allows a foreground service of type specialUse to start from BOOT_COMPLETED; some
/// vendor launch managers (Honor's "App launch", for one) do not deliver the broadcast unless
/// the user lets the app launch on its own.
@Keep
class SignalingBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        Log.d(TAG, "onReceive: $action")
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) return
        // The tenant id is not checked: it is empty on a single-tenant server.
        if (StorageDelegate.getCallbackDispatcher(context) == 0L ||
            StorageDelegate.getCoreUrl(context).isEmpty() ||
            StorageDelegate.getToken(context).isEmpty()
        ) {
            Log.d(TAG, "no stored connection settings - not starting the listener")
            return
        }
        try {
            SignalingForegroundService.start(context)
            Log.i(TAG, "listener started from $action")
        } catch (e: Exception) {
            // A refused start must not crash the app at boot; the next app open starts it.
            Log.e(TAG, "listener start from $action failed", e)
        }
    }

    companion object {
        private const val TAG = "SignalingBootReceiver"
    }
}

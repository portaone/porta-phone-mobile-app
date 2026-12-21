package com.webtrit.signaling_service

import android.content.Context
import android.content.SharedPreferences

/// Thin wrapper over [SharedPreferences] for persisting service configuration.
///
/// Keys mirror what the app writes via Dart before starting the service.
object StorageDelegate {
    private const val PREFS_NAME = "signaling_service"
    private const val KEY_CALLBACK_DISPATCHER = "callback_dispatcher"
    private const val KEY_ON_SYNC_HANDLER = "on_sync_handler"
    private const val KEY_CORE_URL = "core_url"
    private const val KEY_TENANT_ID = "tenant_id"
    private const val KEY_TOKEN = "token"
    private const val KEY_CALL_EVENT_HANDLER = "call_event_handler"
    private const val KEY_CALL_EVENT_HANDLER_LEGACY = "incoming_call_handler"
    private const val KEY_MODULE_FACTORY = "module_factory"
    private const val KEY_TRUSTED_CERTIFICATES = "trusted_certificates_json"
    private const val KEY_NOTIFICATION_TITLE = "notification_title"
    private const val KEY_NOTIFICATION_DESCRIPTION = "notification_description"

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveCallbackDispatcher(context: Context, handle: Long) =
        prefs(context).edit().putLong(KEY_CALLBACK_DISPATCHER, handle).apply()

    fun getCallbackDispatcher(context: Context): Long =
        prefs(context).getLong(KEY_CALLBACK_DISPATCHER, 0L)

    fun saveOnSyncHandler(context: Context, handle: Long) =
        prefs(context).edit().putLong(KEY_ON_SYNC_HANDLER, handle).apply()

    fun getOnSyncHandler(context: Context): Long =
        prefs(context).getLong(KEY_ON_SYNC_HANDLER, 0L)

    fun saveConnectionConfig(context: Context, coreUrl: String, tenantId: String, token: String) {
        prefs(context).edit()
            .putString(KEY_CORE_URL, coreUrl)
            .putString(KEY_TENANT_ID, tenantId)
            .putString(KEY_TOKEN, token)
            .apply()
    }

    /// Whether the settings the listener needs to connect are stored: the Core URL, the token
    /// and the callback dispatcher. They are cleared on logout and when the app leaves
    /// persistent mode, so a stored set also means the listener is wanted. The tenant id is not
    /// part of it: a single-tenant server leaves it empty, and requiring it kept every restart
    /// path (connect, the restart worker, the boot receiver) from starting the listener there.
    fun hasConnectionConfig(context: Context): Boolean =
        getCoreUrl(context).isNotEmpty() &&
            getToken(context).isNotEmpty() &&
            getCallbackDispatcher(context) != 0L

    fun getCoreUrl(context: Context): String = prefs(context).getString(KEY_CORE_URL, "") ?: ""
    fun getTenantId(context: Context): String = prefs(context).getString(KEY_TENANT_ID, "") ?: ""
    fun getToken(context: Context): String = prefs(context).getString(KEY_TOKEN, "") ?: ""

    fun saveCallEventHandler(context: Context, handle: Long) =
        prefs(context).edit().putLong(KEY_CALL_EVENT_HANDLER, handle).apply()

    fun getCallEventHandler(context: Context): Long {
        val p = prefs(context)
        val handle = p.getLong(KEY_CALL_EVENT_HANDLER, 0L)
        if (handle != 0L) return handle
        // Fallback: read the pre-rename key written by older app versions and migrate.
        val legacy = p.getLong(KEY_CALL_EVENT_HANDLER_LEGACY, 0L)
        if (legacy != 0L) p.edit().putLong(KEY_CALL_EVENT_HANDLER, legacy).apply()
        return legacy
    }

    fun saveModuleFactoryHandle(context: Context, handle: Long) =
        prefs(context).edit().putLong(KEY_MODULE_FACTORY, handle).apply()

    fun getModuleFactoryHandle(context: Context): Long =
        prefs(context).getLong(KEY_MODULE_FACTORY, 0L)

    fun saveTrustedCertificatesJson(context: Context, json: String?) =
        prefs(context).edit().putString(KEY_TRUSTED_CERTIFICATES, json).apply()

    fun getTrustedCertificatesJson(context: Context): String? =
        prefs(context).getString(KEY_TRUSTED_CERTIFICATES, null)

    /// The texts of the service's notification in the language the app shows. Kept across
    /// logouts: the service is also started without the app (boot, restart worker) and has to
    /// say the same thing then.
    fun saveNotificationTexts(context: Context, title: String, description: String) {
        prefs(context).edit()
            .putString(KEY_NOTIFICATION_TITLE, title)
            .putString(KEY_NOTIFICATION_DESCRIPTION, description)
            .apply()
    }

    fun getNotificationTitle(context: Context): String? = prefs(context).getString(KEY_NOTIFICATION_TITLE, null)
    fun getNotificationDescription(context: Context): String? =
        prefs(context).getString(KEY_NOTIFICATION_DESCRIPTION, null)

    /// Removes stored credentials so that a reboot after logout does not
    /// restart the service with stale tokens.
    fun clearConnectionConfig(context: Context) {
        prefs(context).edit()
            .remove(KEY_CORE_URL)
            .remove(KEY_TENANT_ID)
            .remove(KEY_TOKEN)
            .remove(KEY_TRUSTED_CERTIFICATES)
            .apply()
    }
}

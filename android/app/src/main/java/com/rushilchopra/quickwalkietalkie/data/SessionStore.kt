package com.rushilchopra.quickwalkietalkie.data

import android.content.Context

class SessionStore(context: Context) {
    private val prefs = context.getSharedPreferences("qwt.session", Context.MODE_PRIVATE)

    var token: String?
        get() = prefs.getString("token", null)
        set(value) {
            prefs.edit().putString("token", value).apply()
        }

    /** Last known signed-in profile (JSON), so the app stays signed in while the server is unreachable. */
    var cachedUser: String?
        get() = prefs.getString("user", null)
        set(value) {
            prefs.edit().putString("user", value).apply()
        }

    var pendingPushToken: String?
        get() = prefs.getString("push", null)
        set(value) {
            prefs.edit().putString("push", value).apply()
        }

    var recentTalk: List<String>
        get() = prefs.getString("recent", "")?.split(",")?.filter { it.isNotBlank() } ?: emptyList()
        set(value) {
            prefs.edit().putString("recent", value.joinToString(",")).apply()
        }

    var soundEnabled: Boolean
        get() = prefs.getBoolean("sound", true)
        set(value) { prefs.edit().putBoolean("sound", value).apply() }

    var hapticsEnabled: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(value) { prefs.edit().putBoolean("haptics", value).apply() }

    var didOnboard: Boolean
        get() = prefs.getBoolean("onboard", false)
        set(value) { prefs.edit().putBoolean("onboard", value).apply() }

    var favoriteId: String?
        get() = prefs.getString("favorite", null)
        set(value) { prefs.edit().putString("favorite", value).apply() }

    fun clear() {
        prefs.edit().remove("token").remove("user").apply()
    }
}

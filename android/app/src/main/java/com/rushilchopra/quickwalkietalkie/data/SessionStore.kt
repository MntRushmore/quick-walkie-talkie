package com.rushilchopra.quickwalkietalkie.data

import android.content.Context

class SessionStore(context: Context) {
    private val prefs = context.getSharedPreferences("qwt.session", Context.MODE_PRIVATE)

    var token: String?
        get() = prefs.getString("token", null)
        set(value) {
            prefs.edit().putString("token", value).apply()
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

    fun clear() {
        prefs.edit().remove("token").apply()
    }
}

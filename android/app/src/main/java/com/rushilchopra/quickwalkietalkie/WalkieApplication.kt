package com.rushilchopra.quickwalkietalkie

import android.app.Application
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.rushilchopra.quickwalkietalkie.data.SessionStore

class WalkieApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        instance = this
        if (BuildConfig.FIREBASE_CONFIGURED) {
            runCatching { FirebaseApp.initializeApp(this) }
            runCatching {
                FirebaseMessaging.getInstance().token.addOnSuccessListener { token ->
                    SessionStore(this).pendingPushToken = token
                }
            }
        }
    }

    companion object {
        lateinit var instance: WalkieApplication
            private set
    }
}

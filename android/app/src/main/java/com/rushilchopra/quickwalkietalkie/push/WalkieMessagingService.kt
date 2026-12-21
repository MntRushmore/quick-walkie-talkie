package com.rushilchopra.quickwalkietalkie.push

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.rushilchopra.quickwalkietalkie.data.SessionStore

class WalkieMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        SessionStore(this).pendingPushToken = token
    }

    override fun onMessageReceived(message: RemoteMessage) {
        // Foreground polling and the next app resume refresh inbox and invites.
    }
}

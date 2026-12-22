package com.rushilchopra.quickwalkietalkie.push

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.rushilchopra.quickwalkietalkie.MainActivity
import com.rushilchopra.quickwalkietalkie.R
import com.rushilchopra.quickwalkietalkie.data.SessionStore

class WalkieMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        SessionStore(this).pendingPushToken = token
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val fromUserId = message.data["fromUserId"].orEmpty()
        val clipId = message.data["clipId"].orEmpty()
        val fromName = message.data["fromName"] ?: message.notification?.title ?: "A friend"
        val body = message.notification?.body
            ?: message.data["body"]
            ?: "$fromName sent you a walkie-talkie message"
        showNotification(fromName, body, fromUserId, clipId)
    }

    private fun showNotification(title: String, body: String, fromUserId: String, clipId: String) {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Walkie messages", NotificationManager.IMPORTANCE_HIGH),
        )
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_FROM_USER_ID, fromUserId)
            putExtra(MainActivity.EXTRA_CLIP_ID, clipId)
        }
        val pending = PendingIntent.getActivity(
            this,
            fromUserId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        manager.notify(clipId.ifBlank { fromUserId }.hashCode(), notification)
    }

    companion object {
        const val CHANNEL = "walkie_messages"
    }
}

package com.rushilchopra.quickwalkietalkie.data

data class UserProfile(
    val id: String,
    val displayName: String,
    val phone: String?,
    val hasApple: Boolean,
    val hasGoogle: Boolean,
    val needsPhone: Boolean,
)

data class Contact(
    val id: String,
    val displayName: String,
    val phone: String?,
    val online: Boolean,
    val nickname: String? = null,
    val muted: Boolean = false,
    val favorite: Boolean = false,
    val unreadCount: Int = 0,
)

data class InvitePerson(val id: String, val displayName: String)

data class Invite(
    val id: String,
    val status: String,
    val phone: String,
    val createdAt: Double,
    val from: InvitePerson?,
    val to: InvitePerson?,
)

data class VoiceClip(
    val id: String,
    val fromUserId: String,
    val toUserId: String,
    val mime: String,
    val durationMs: Int,
    val playedAt: Double? = null,
    val deliveredAt: Double? = null,
)

data class PhoneContact(val id: String, val name: String, val phone: String)

data class AuthResponse(val token: String, val user: UserProfile)

data class OtpResponse(val phone: String, val devCode: String?)

object InviteCopy {
    const val APP_STORE = "https://apps.apple.com/app/id6849696694"
    const val PLAY_STORE = "https://play.google.com/store/apps/details?id=com.rushilchopra.quickwalkietalkie"

    fun message(from: String?): String {
        val who = from?.takeIf { it.isNotBlank() } ?: "A friend"
        return "$who invited you to Quick Walkie Talkie. Download the app, sign in with this phone number, and tap Accept before we can talk.\n\nAndroid: $PLAY_STORE\niPhone, iPad, Apple Watch: $APP_STORE"
    }
}

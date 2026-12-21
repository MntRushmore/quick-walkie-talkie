package com.rushilchopra.quickwalkietalkie.data

data class UserProfile(
    val id: String,
    val displayName: String,
    val phone: String?,
    val hasApple: Boolean,
    val needsPhone: Boolean,
)

data class Contact(
    val id: String,
    val displayName: String,
    val phone: String?,
    val online: Boolean,
) {
    companion object {
        val echo = Contact("echo", "Echo Test", null, true)
    }
}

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
)

data class PhoneContact(val id: String, val name: String, val phone: String)

data class AuthResponse(val token: String, val user: UserProfile)

data class OtpResponse(val phone: String, val devCode: String?)

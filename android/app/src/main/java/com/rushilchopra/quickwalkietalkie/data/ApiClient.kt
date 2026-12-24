package com.rushilchopra.quickwalkietalkie.data

import com.rushilchopra.quickwalkietalkie.BuildConfig
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

class ApiException(message: String, val unauthorized: Boolean = false) : Exception(message)

class ApiClient {
    var token: String? = null
    private val jsonType = "application/json; charset=utf-8".toMediaType()
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    fun requestOtp(phone: String): OtpResponse {
        val body = post("/auth/otp/request", JSONObject().put("phone", phone), authed = false)
        return OtpResponse(body.getString("phone"), body.optString("devCode").ifBlank { null })
    }

    fun verifyOtp(phone: String, code: String): AuthResponse {
        val body = post("/auth/otp/verify", JSONObject().put("phone", phone).put("code", code), authed = false)
        return AuthResponse(body.getString("token"), parseUser(body.getJSONObject("user")))
    }

    fun signInGoogle(identityToken: String, fullName: String?, nonce: String?): AuthResponse {
        val payload = JSONObject().put("identityToken", identityToken)
        if (!fullName.isNullOrBlank()) payload.put("fullName", fullName)
        if (!nonce.isNullOrBlank()) payload.put("nonce", nonce)
        val body = post("/auth/google", payload, authed = false)
        return AuthResponse(body.getString("token"), parseUser(body.getJSONObject("user")))
    }

    fun signInFirebase(idToken: String): AuthResponse {
        val body = post("/auth/firebase", JSONObject().put("idToken", idToken), authed = false)
        return AuthResponse(body.getString("token"), parseUser(body.getJSONObject("user")))
    }

    fun wake() {
        runCatching { get("/health") }
    }

    fun me(): UserProfile = parseUser(get("/me").getJSONObject("user"))

    fun updateDisplayName(displayName: String): UserProfile {
        return parseUser(patch("/me", JSONObject().put("displayName", displayName)).getJSONObject("user"))
    }

    fun logout() {
        post("/auth/logout", JSONObject())
    }

    fun deleteAccount() {
        send("/me", "DELETE")
    }

    fun registerPushToken(token: String) {
        post("/devices/push", JSONObject().put("token", token).put("platform", "android"))
    }

    fun sendInvite(phone: String) {
        post("/invites", JSONObject().put("phone", phone))
    }

    fun invites(): Pair<List<Invite>, List<Invite>> {
        val body = get("/invites")
        return parseInvites(body.getJSONArray("incoming")) to parseInvites(body.getJSONArray("outgoing"))
    }

    fun acceptInvite(id: String) {
        post("/invites/$id/accept", JSONObject())
    }

    fun declineInvite(id: String) {
        post("/invites/$id/decline", JSONObject())
    }

    fun contacts(): List<Contact> {
        val array = get("/contacts").getJSONArray("contacts")
        return (0 until array.length()).map { parseContact(array.getJSONObject(it)) }
    }

    fun removeContact(id: String) {
        send("/contacts/$id", "DELETE")
    }

    fun blockContact(id: String) {
        post("/contacts/$id/block", JSONObject())
    }

    fun uploadClip(toUserId: String, audio: ByteArray, durationMs: Int, clientNonce: String): VoiceClip {
        val body = post(
            "/clips",
            JSONObject()
                .put("toUserId", toUserId)
                .put("audio", android.util.Base64.encodeToString(audio, android.util.Base64.NO_WRAP))
                .put("mime", "audio/mp4")
                .put("durationMs", durationMs)
                .put("clientNonce", clientNonce),
        )
        return parseClip(body.getJSONObject("clip"))
    }

    fun history(withUserId: String): List<VoiceClip> {
        val array = get("/clips/history?withUserId=$withUserId").getJSONArray("clips")
        return (0 until array.length()).map { parseClip(array.getJSONObject(it)) }
    }

    fun updateContact(id: String, nickname: String? = null, muted: Boolean? = null, favorite: Boolean? = null): Contact {
        val payload = JSONObject()
        if (nickname != null) payload.put("nickname", nickname)
        if (muted != null) payload.put("muted", muted)
        if (favorite != null) payload.put("favorite", favorite)
        return parseContact(patch("/contacts/$id", payload).getJSONObject("contact"))
    }

    fun inbox(): List<VoiceClip> {
        val array = get("/clips/inbox").getJSONArray("clips")
        return (0 until array.length()).map { parseClip(array.getJSONObject(it)) }
    }

    fun downloadClip(id: String): ByteArray {
        val request = Request.Builder()
            .url(url("/clips/$id/audio"))
            .header("Authorization", "Bearer ${token.orEmpty()}")
            .get()
            .build()
        client.newCall(request).execute().use { response ->
            val bytes = response.body?.bytes() ?: ByteArray(0)
            if (response.code == 401) throw ApiException("Please sign in again.", unauthorized = true)
            if (!response.isSuccessful) throw ApiException("Could not download clip.")
            return bytes
        }
    }

    fun markPlayed(id: String) {
        post("/clips/$id/played", JSONObject())
    }

    fun websocketUrl(): String {
        val base = BuildConfig.API_BASE_URL.replace("https://", "wss://").replace("http://", "ws://")
        return "$base/ws?token=${token.orEmpty()}"
    }

    private fun parseUser(obj: JSONObject) = UserProfile(
        id = obj.getString("id"),
        displayName = obj.getString("displayName"),
        phone = obj.optString("phone").ifBlank { null },
        hasApple = obj.optBoolean("hasApple"),
        hasGoogle = obj.optBoolean("hasGoogle"),
        needsPhone = obj.optBoolean("needsPhone"),
    )

    private fun parseContact(obj: JSONObject) = Contact(
        id = obj.getString("id"),
        displayName = obj.getString("displayName"),
        phone = obj.optString("phone").ifBlank { null },
        online = obj.optBoolean("online"),
        nickname = obj.optString("nickname").ifBlank { null },
        muted = obj.optBoolean("muted"),
        favorite = obj.optBoolean("favorite"),
        unreadCount = obj.optInt("unreadCount"),
    )

    private fun parseInvites(array: JSONArray): List<Invite> =
        (0 until array.length()).map { index ->
            val obj = array.getJSONObject(index)
            Invite(
                id = obj.getString("id"),
                status = obj.getString("status"),
                phone = obj.getString("phone"),
                createdAt = obj.optDouble("createdAt"),
                from = obj.optJSONObject("from")?.let { InvitePerson(it.getString("id"), it.getString("displayName")) },
                to = obj.optJSONObject("to")?.let { InvitePerson(it.getString("id"), it.getString("displayName")) },
            )
        }

    private fun parseClip(obj: JSONObject) = VoiceClip(
        id = obj.getString("id"),
        fromUserId = obj.getString("fromUserId"),
        toUserId = obj.getString("toUserId"),
        mime = obj.optString("mime", "audio/mp4"),
        durationMs = obj.optInt("durationMs"),
        playedAt = if (obj.isNull("playedAt")) null else obj.optDouble("playedAt"),
        deliveredAt = if (obj.isNull("deliveredAt")) null else obj.optDouble("deliveredAt"),
    )

    private fun get(path: String) = send(path, "GET")
    private fun post(path: String, body: JSONObject, authed: Boolean = true) = send(path, "POST", body, authed)
    private fun patch(path: String, body: JSONObject) = send(path, "PATCH", body)

    private fun send(path: String, method: String, body: JSONObject? = null, authed: Boolean = true): JSONObject {
        val builder = Request.Builder().url(url(path)).header("Accept", "application/json")
        if (authed && !token.isNullOrBlank()) builder.header("Authorization", "Bearer $token")
        val requestBody = body?.toString()?.toRequestBody(jsonType)
        when (method) {
            "GET" -> builder.get()
            "DELETE" -> builder.delete()
            "PATCH" -> builder.patch(requestBody ?: "{}".toRequestBody(jsonType))
            else -> builder.post(requestBody ?: "{}".toRequestBody(jsonType))
        }
        client.newCall(builder.build()).execute().use { response ->
            val text = response.body?.string().orEmpty()
            val json = runCatching { JSONObject(text) }.getOrElse { JSONObject() }
            if (response.code == 401) throw ApiException(json.optString("error", "Please sign in again."), unauthorized = true)
            if (!response.isSuccessful) throw ApiException(json.optString("error", "Request failed (${response.code})."))
            return json
        }
    }

    private fun url(path: String) = BuildConfig.API_BASE_URL.trimEnd('/') + path
}

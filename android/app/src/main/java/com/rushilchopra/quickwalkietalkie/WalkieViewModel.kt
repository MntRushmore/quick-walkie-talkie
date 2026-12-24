package com.rushilchopra.quickwalkietalkie

import android.app.Application
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.rushilchopra.quickwalkietalkie.audio.AudioEngine
import com.rushilchopra.quickwalkietalkie.data.ApiClient
import com.rushilchopra.quickwalkietalkie.data.ApiException
import com.rushilchopra.quickwalkietalkie.data.Contact
import com.rushilchopra.quickwalkietalkie.data.Invite
import com.rushilchopra.quickwalkietalkie.data.InviteCopy
import com.rushilchopra.quickwalkietalkie.data.PhoneNumber
import com.rushilchopra.quickwalkietalkie.data.SessionStore
import com.rushilchopra.quickwalkietalkie.data.UserProfile
import com.rushilchopra.quickwalkietalkie.data.VoiceClip
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject

class WalkieViewModel(application: Application) : AndroidViewModel(application) {
    private val store = SessionStore(application)
    private val api = ApiClient()
    private val audio = AudioEngine(application)
    private val http = OkHttpClient()
    private var socket: WebSocket? = null
    private var pollJob: Job? = null

    var user by mutableStateOf<UserProfile?>(null)
        private set
    var contacts by mutableStateOf<List<Contact>>(emptyList())
        private set
    var incomingInvites by mutableStateOf<List<Invite>>(emptyList())
        private set
    var outgoingInvites by mutableStateOf<List<Invite>>(emptyList())
        private set
    var inbox by mutableStateOf<List<VoiceClip>>(emptyList())
        private set
    var selectedContactId by mutableStateOf("")
        private set
    var history by mutableStateOf<List<VoiceClip>>(emptyList())
        private set
    var lastSendStatus by mutableStateOf<String?>(null)
        private set
    var showOnboarding by mutableStateOf(!store.didOnboard)
    var pendingSms by mutableStateOf<Pair<String, String>?>(null)
    var recentIds by mutableStateOf(store.recentTalk)
        private set
    var errorMessage by mutableStateOf<String?>(null)
    var statusMessage by mutableStateOf<String?>(null)
    var incomingFrom by mutableStateOf<String?>(null)
        private set
    var isRecording by mutableStateOf(false)
        private set
    var recordingStartedAt by mutableStateOf(0L)
        private set
    var realtimeConnected by mutableStateOf(false)
        private set
    var busy by mutableStateOf(false)
        private set

    // A saved token means signed in; the profile may still be loading while the free server wakes up.
    val isSignedIn: Boolean get() = !api.token.isNullOrBlank()

    val carouselContacts: List<Contact>
        get() {
            return contacts.sortedWith(
                compareByDescending<Contact> { it.favorite }
                    .thenBy { recentIds.indexOf(it.id).let { idx -> if (idx < 0) Int.MAX_VALUE else idx } }
                    .thenBy { it.displayName.lowercase() },
            )
        }

    val selectedContact: Contact?
        get() = carouselContacts.firstOrNull { it.id == selectedContactId } ?: carouselContacts.firstOrNull()

    fun bootstrap() {
        val token = store.token ?: return
        api.token = token
        // Show the cached profile right away so a slow or unreachable server never looks like a sign-out.
        if (user == null) user = loadCachedUser()
        viewModelScope.launch { restore() }
    }

    private fun loadCachedUser(): UserProfile? {
        val raw = store.cachedUser ?: return null
        return runCatching {
            val json = org.json.JSONObject(raw)
            UserProfile(
                id = json.getString("id"),
                displayName = json.optString("displayName"),
                phone = if (json.isNull("phone")) null else json.optString("phone").ifBlank { null },
                hasApple = json.optBoolean("hasApple"),
                hasGoogle = json.optBoolean("hasGoogle"),
                needsPhone = json.optBoolean("needsPhone"),
            )
        }.getOrNull()
    }

    private fun cacheUser(profile: UserProfile?) {
        profile ?: return
        store.cachedUser = org.json.JSONObject()
            .put("id", profile.id)
            .put("displayName", profile.displayName)
            .put("phone", profile.phone ?: org.json.JSONObject.NULL)
            .put("hasApple", profile.hasApple)
            .put("hasGoogle", profile.hasGoogle)
            .put("needsPhone", profile.needsPhone)
            .toString()
    }

    fun onForeground() {
        if (isSignedIn) {
            viewModelScope.launch { refreshAll() }
            startPolling()
            connectRealtime()
        }
    }

    fun onBackground() {
        pollJob?.cancel()
    }

    fun selectContact(id: String) {
        if (carouselContacts.any { it.id == id }) {
            selectedContactId = id
            loadHistory()
        }
    }

    /** Verification id from Firebase phone auth; null when the server SMS path (or demo number) is used. */
    var firebaseVerificationId: String? = null
        private set
    var firebasePhoneFlow = false
        private set

    /**
     * Starts phone sign-in. Uses Firebase Authentication (SMS sent by Firebase) when configured,
     * except for the App Review demo number which uses the fixed server code.
     * Returns (normalized phone, devCode hint, signedInAutomatically).
     */
    suspend fun startPhoneSignIn(activity: android.app.Activity?, phone: String): Triple<String, String?, Boolean>? {
        val e164 = PhoneNumber.toE164(phone) ?: run {
            errorMessage = "Enter a valid phone number."
            return null
        }
        firebaseVerificationId = null
        firebasePhoneFlow = false
        if (activity != null && e164 != FirebasePhoneAuthHelper.REVIEW_NUMBER && FirebasePhoneAuthHelper.isAvailable(activity)) {
            return try {
                val verificationId = FirebasePhoneAuthHelper.sendCode(activity, e164)
                firebasePhoneFlow = true
                firebaseVerificationId = verificationId
                if (verificationId == null && FirebasePhoneAuthHelper.wasAutoVerified()) {
                    val idToken = FirebasePhoneAuthHelper.confirmCode(null, "")
                    val response = withContext(Dispatchers.IO) { api.signInFirebase(idToken) }
                    completeSignIn(response.token, response.user)
                    Triple(e164, null, true)
                } else {
                    Triple(e164, null, false)
                }
            } catch (error: Exception) {
                errorMessage = error.message ?: "Could not send the verification code."
                null
            }
        }
        return requestOtp(phone)?.let { Triple(it.first, it.second, false) }
    }

    suspend fun verifyPhoneCode(phone: String, code: String): Boolean {
        if (!firebasePhoneFlow) return verifyOtp(phone, code)
        return try {
            val idToken = FirebasePhoneAuthHelper.confirmCode(firebaseVerificationId, code)
            val response = withContext(Dispatchers.IO) { api.signInFirebase(idToken) }
            completeSignIn(response.token, response.user)
            true
        } catch (error: Exception) {
            errorMessage = error.message ?: "That code is invalid or expired."
            false
        }
    }

    suspend fun requestOtp(phone: String): Pair<String, String?>? {
        val e164 = PhoneNumber.toE164(phone) ?: run {
            errorMessage = "Enter a valid phone number."
            return null
        }
        return withContext(Dispatchers.IO) {
            runCatching { api.requestOtp(e164) }
                .onFailure { errorMessage = it.message }
                .getOrNull()
                ?.let { it.phone to it.devCode }
        }
    }

    suspend fun verifyOtp(phone: String, code: String): Boolean = withContext(Dispatchers.IO) {
        runCatching { api.verifyOtp(phone, code) }
            .onSuccess { completeSignIn(it.token, it.user) }
            .onFailure { errorMessage = it.message }
            .isSuccess
    }

    suspend fun signInGoogle(activityContext: android.content.Context): Boolean {
        return try {
            withContext(Dispatchers.IO) { api.wake() }
            val (token, name, nonce) = GoogleSignInHelper.signIn(activityContext)
            val response = withContext(Dispatchers.IO) { api.signInGoogle(token, name, nonce) }
            completeSignIn(response.token, response.user)
            true
        } catch (error: androidx.credentials.exceptions.GetCredentialCancellationException) {
            false
        } catch (error: Exception) {
            errorMessage = error.message
            false
        }
    }

    suspend fun sendInvite(phone: String): Boolean {
        val e164 = PhoneNumber.toE164(phone) ?: run {
            errorMessage = "Enter a valid phone number."
            return false
        }
        busy = true
        return try {
            withContext(Dispatchers.IO) { api.sendInvite(e164) }
            refreshAll()
            statusMessage = "Invite sent. They must Accept before you can talk."
            pendingSms = e164 to InviteCopy.message(user?.displayName)
            true
        } catch (error: Exception) {
            errorMessage = error.message
            false
        } finally {
            busy = false
        }
    }

    fun accept(invite: Invite) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.acceptInvite(invite.id) } }
            .onSuccess {
                refreshAll()
                invite.from?.id?.let { markRecent(it, focus = true) }
            }
            .onFailure { errorMessage = it.message }
    }

    fun decline(invite: Invite) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.declineInvite(invite.id) } }
            .onSuccess { refreshAll() }
            .onFailure { errorMessage = it.message }
    }

    fun startTalk() {
        val contact = selectedContact ?: return
        errorMessage = null
        lastSendStatus = null
        try {
            audio.startRecording()
            isRecording = true
            recordingStartedAt = System.currentTimeMillis()
            vibrate(30)
            markRecent(contact.id)
            sendSocket(JSONObject().put("type", "talk_start").put("toUserId", contact.id))
        } catch (_: Exception) {
            errorMessage = "Could not start recording. Allow microphone access."
        }
    }

    fun finishTalk() {
        val recorded = audio.stopRecording() ?: return
        isRecording = false
        vibrate(20)
        val contact = selectedContact ?: return
        val nonce = java.util.UUID.randomUUID().toString()
        lastSendStatus = "Sending…"
        val encoded = android.util.Base64.encodeToString(recorded.first, android.util.Base64.NO_WRAP)
        sendSocket(
            JSONObject()
                .put("type", "talk_end")
                .put("toUserId", contact.id)
                .put("durationMs", recorded.second)
                .put("mime", "audio/mp4")
                .put("audio", encoded)
                .put("clientNonce", nonce),
        )
        viewModelScope.launch(Dispatchers.IO) {
            runCatching { api.uploadClip(contact.id, recorded.first, recorded.second, nonce) }
                .onSuccess { clip ->
                    lastSendStatus = if (clip.deliveredAt != null) "Delivered" else "Sent"
                    loadHistory()
                }
                .onFailure {
                    lastSendStatus = if (realtimeConnected) "Sent live" else "Could not send"
                }
        }
    }

    fun playClip(clip: VoiceClip) = viewModelScope.launch {
        try {
            val data = withContext(Dispatchers.IO) { api.downloadClip(clip.id) }
            if (store.soundEnabled) audio.play(data)
            withContext(Dispatchers.IO) { api.markPlayed(clip.id) }
            if (clip.fromUserId.isNotBlank()) markRecent(clip.fromUserId, focus = true)
            refreshAll()
        } catch (error: Exception) {
            errorMessage = error.message
        }
    }

    fun saveDisplayName(name: String) = viewModelScope.launch {
        try {
            user = withContext(Dispatchers.IO) { api.updateDisplayName(name.trim()) }
            statusMessage = "Name saved"
        } catch (error: Exception) {
            errorMessage = error.message
        }
    }

    fun signOut() = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.logout() } }
        signOutLocal()
    }

    fun deleteAccount() = viewModelScope.launch {
        try {
            withContext(Dispatchers.IO) { api.deleteAccount() }
            signOutLocal()
        } catch (error: Exception) {
            errorMessage = error.message
        }
    }

    fun remove(contact: Contact) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.removeContact(contact.id) } }
            .onSuccess { refreshAll() }
            .onFailure { errorMessage = it.message }
    }

    fun block(contact: Contact) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.blockContact(contact.id) } }
            .onSuccess { refreshAll() }
            .onFailure { errorMessage = it.message }
    }

    private suspend fun restore() {
        try {
            user = withContext(Dispatchers.IO) { api.me() }
            cacheUser(user)
            restoreAttempts = 0
            refreshAll()
            connectRealtime()
            registerPushIfNeeded()
            startPolling()
        } catch (error: ApiException) {
            // Only a real 401 from the server signs out locally.
            if (error.unauthorized) {
                signOutLocal()
            } else {
                scheduleRestoreRetry()
            }
        } catch (_: Exception) {
            // Network error, timeout, or the free server waking up: keep the session and retry.
            scheduleRestoreRetry()
        }
    }

    private var restoreRetryJob: kotlinx.coroutines.Job? = null
    private var restoreAttempts = 0

    private fun scheduleRestoreRetry() {
        if (api.token.isNullOrBlank()) return
        if (restoreRetryJob?.isActive == true) return
        restoreAttempts += 1
        val delayMs = (2_000L * restoreAttempts).coerceAtMost(30_000L)
        restoreRetryJob = viewModelScope.launch {
            kotlinx.coroutines.delay(delayMs)
            if (!api.token.isNullOrBlank()) restore()
        }
        connectRealtime()
        startPolling()
    }

    private suspend fun completeSignIn(token: String, profile: UserProfile) {
        api.token = token
        store.token = token
        user = profile
        cacheUser(profile)
        refreshAll()
        connectRealtime()
        registerPushIfNeeded()
        startPolling()
    }

    private suspend fun refreshAll() {
        if (api.token.isNullOrBlank()) return
        if (user == null) {
            // Session kept through an earlier network failure before any profile was cached.
            try {
                user = withContext(Dispatchers.IO) { api.me() }
            } catch (error: ApiException) {
                if (error.unauthorized) signOutLocal()
                return
            } catch (_: Exception) {
                return
            }
        }
        cacheUser(user)
        try {
            val loadedContacts = withContext(Dispatchers.IO) { api.contacts() }
            val invites = withContext(Dispatchers.IO) { api.invites() }
            val clips = withContext(Dispatchers.IO) { api.inbox() }
            contacts = loadedContacts
            incomingInvites = invites.first
            outgoingInvites = invites.second
            inbox = clips
            if (carouselContacts.none { it.id == selectedContactId }) {
                selectedContactId = carouselContacts.firstOrNull()?.id.orEmpty()
            }
            loadHistory()
        } catch (error: ApiException) {
            if (error.unauthorized) signOutLocal() else errorMessage = error.message
        } catch (error: Exception) {
            errorMessage = error.message
        }
    }

    private fun startPolling() {
        pollJob?.cancel()
        pollJob = viewModelScope.launch {
            while (isActive) {
                delay(4_000)
                refreshAll()
            }
        }
    }

    private fun connectRealtime() {
        val token = api.token ?: return
        socket?.cancel()
        val request = Request.Builder().url(api.websocketUrl()).build()
        socket = http.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                realtimeConnected = true
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                handleRealtime(JSONObject(text))
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                realtimeConnected = false
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                realtimeConnected = false
                viewModelScope.launch {
                    delay(1_500)
                    if (api.token == token) connectRealtime()
                }
            }
        })
    }

    private fun handleRealtime(event: JSONObject) {
        when (event.optString("type")) {
            "welcome" -> realtimeConnected = true
            "presence" -> {
                val userId = event.optString("userId")
                val online = event.optBoolean("online")
                contacts = contacts.map { if (it.id == userId) it.copy(online = online) else it }
            }
            "invite", "invite_accepted" -> viewModelScope.launch { refreshAll() }
            "incoming_start" -> {
                incomingFrom = event.optString("fromName", "Friend")
                event.optString("fromUserId").takeIf { it.isNotBlank() }?.let { markRecent(it, focus = true) }
                vibrate(40)
            }
            "incoming_end" -> {
                incomingFrom = null
                val audioB64 = event.optString("audio")
                if (audioB64.isNotBlank()) {
                    if (store.soundEnabled) audio.play(android.util.Base64.decode(audioB64, android.util.Base64.DEFAULT))
                    vibrate(40)
                } else {
                    val clipId = event.optString("clipId")
                    if (clipId.isNotBlank()) {
                        playClip(VoiceClip(clipId, event.optString("fromUserId"), "", "audio/mp4", 0))
                    }
                }
            }
            "clip_ready" -> {
                event.optString("fromUserId").takeIf { it.isNotBlank() }?.let { markRecent(it, focus = true) }
                viewModelScope.launch { refreshAll() }
            }
        }
    }

    private fun sendSocket(payload: JSONObject) {
        socket?.send(payload.toString())
    }

    private fun registerPushIfNeeded() {
        val push = store.pendingPushToken ?: return
        viewModelScope.launch(Dispatchers.IO) {
            runCatching { api.registerPushToken(push) }
        }
    }

    private fun markRecent(id: String, focus: Boolean = false) {
        val order = listOf(id) + recentIds.filter { it != id }
        recentIds = order.take(24)
        store.recentTalk = recentIds
        if (focus) selectedContactId = id
    }

    private fun signOutLocal() {
        pollJob?.cancel()
        socket?.cancel()
        socket = null
        store.clear()
        api.token = null
        user = null
        contacts = emptyList()
        incomingInvites = emptyList()
        outgoingInvites = emptyList()
        inbox = emptyList()
        selectedContactId = ""
        realtimeConnected = false
        history = emptyList()
        lastSendStatus = null
    }

    fun finishOnboarding() {
        store.didOnboard = true
        showOnboarding = false
    }

    fun openFromNotification(fromUserId: String, clipId: String) {
        if (fromUserId.isNotBlank()) markRecent(fromUserId, focus = true)
        viewModelScope.launch {
            refreshAll()
            inbox.firstOrNull { it.id == clipId }?.let { playClip(it) }
        }
    }

    fun loadHistory() {
        val contact = selectedContact ?: run {
            history = emptyList()
            return
        }
        viewModelScope.launch {
            history = runCatching { withContext(Dispatchers.IO) { api.history(contact.id) } }.getOrDefault(emptyList())
        }
    }

    fun setMuted(contact: Contact, muted: Boolean) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.updateContact(contact.id, muted = muted) } }
            .onSuccess { refreshAll() }
            .onFailure { errorMessage = it.message }
    }

    fun setFavorite(contact: Contact) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.updateContact(contact.id, favorite = true) } }
            .onSuccess {
                store.favoriteId = contact.id
                refreshAll()
            }
            .onFailure { errorMessage = it.message }
    }

    fun setNickname(contact: Contact, nickname: String) = viewModelScope.launch {
        runCatching { withContext(Dispatchers.IO) { api.updateContact(contact.id, nickname = nickname) } }
            .onSuccess { refreshAll() }
            .onFailure { errorMessage = it.message }
    }

    fun toggleSound() {
        store.soundEnabled = !store.soundEnabled
    }

    fun toggleHaptics() {
        store.hapticsEnabled = !store.hapticsEnabled
    }

    val soundEnabled: Boolean get() = store.soundEnabled
    val hapticsEnabled: Boolean get() = store.hapticsEnabled

    private fun vibrate(ms: Long) {
        if (!store.hapticsEnabled) return
        val context = getApplication<Application>()
        val vibrator = if (android.os.Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        }
        vibrator?.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
    }
}

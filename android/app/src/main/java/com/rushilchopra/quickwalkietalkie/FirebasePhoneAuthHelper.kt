package com.rushilchopra.quickwalkietalkie

import android.app.Activity
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseException
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.PhoneAuthCredential
import com.google.firebase.auth.PhoneAuthOptions
import com.google.firebase.auth.PhoneAuthProvider
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.tasks.await
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** Phone verification through Firebase Authentication (SMS sent by Firebase). */
object FirebasePhoneAuthHelper {
    const val REVIEW_NUMBER = "+15550100100"

    fun isAvailable(activity: Activity): Boolean =
        BuildConfig.FIREBASE_CONFIGURED && runCatching { FirebaseApp.getApps(activity).isNotEmpty() || FirebaseApp.initializeApp(activity) != null }.getOrDefault(false)

    /** Sends the SMS. Returns a verification id, or null if Android verified the number automatically. */
    suspend fun sendCode(activity: Activity, phoneE164: String): String? = suspendCancellableCoroutine { cont ->
        val callbacks = object : PhoneAuthProvider.OnVerificationStateChangedCallbacks() {
            override fun onVerificationCompleted(credential: PhoneAuthCredential) {
                autoCredential = credential
                if (cont.isActive) cont.resume(null)
            }

            override fun onVerificationFailed(e: FirebaseException) {
                if (cont.isActive) cont.resumeWithException(e)
            }

            override fun onCodeSent(verificationId: String, token: PhoneAuthProvider.ForceResendingToken) {
                if (cont.isActive) cont.resume(verificationId)
            }
        }
        val options = PhoneAuthOptions.newBuilder(FirebaseAuth.getInstance())
            .setPhoneNumber(phoneE164)
            .setTimeout(60L, TimeUnit.SECONDS)
            .setActivity(activity)
            .setCallbacks(callbacks)
            .build()
        PhoneAuthProvider.verifyPhoneNumber(options)
    }

    @Volatile
    private var autoCredential: PhoneAuthCredential? = null

    /** Confirms the code and returns a Firebase ID token for the Quick Walkie Talkie server. */
    suspend fun confirmCode(verificationId: String?, code: String): String {
        val credential = if (verificationId != null) {
            PhoneAuthProvider.getCredential(verificationId, code)
        } else {
            autoCredential ?: throw IllegalStateException("Send a new code and try again.")
        }
        val auth = FirebaseAuth.getInstance()
        val result = auth.signInWithCredential(credential).await()
        val token = result.user?.getIdToken(false)?.await()?.token
            ?: throw IllegalStateException("Phone verification did not return a token.")
        auth.signOut()
        autoCredential = null
        return token
    }

    fun wasAutoVerified(): Boolean = autoCredential != null
}

package com.rushilchopra.quickwalkietalkie

import android.content.Context
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import java.util.UUID

object GoogleSignInHelper {
    val isConfigured: Boolean get() = BuildConfig.GOOGLE_WEB_CLIENT_ID.isNotBlank()

    suspend fun signIn(context: Context): Triple<String, String?, String> {
        if (!isConfigured) {
            throw IllegalStateException("Google sign-in needs GOOGLE_WEB_CLIENT_ID in the Android build configuration.")
        }
        val nonce = UUID.randomUUID().toString()
        val option = GetGoogleIdOption.Builder()
            .setFilterByAuthorizedAccounts(false)
            .setServerClientId(BuildConfig.GOOGLE_WEB_CLIENT_ID)
            .setNonce(nonce)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        try {
            val result = CredentialManager.create(context).getCredential(context, request)
            val credential = result.credential
            if (credential is CustomCredential && credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                val google = GoogleIdTokenCredential.createFrom(credential.data)
                return Triple(google.idToken, google.displayName, nonce)
            }
            throw IllegalStateException("Google did not return an ID token.")
        } catch (error: GetCredentialCancellationException) {
            throw error
        }
    }
}

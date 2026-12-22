package com.rushilchopra.quickwalkietalkie

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.runtime.LaunchedEffect
import com.rushilchopra.quickwalkietalkie.ui.WalkieRoot
import com.rushilchopra.quickwalkietalkie.ui.WalkieTheme

class MainActivity : ComponentActivity() {
    private val model: WalkieViewModel by viewModels()

    private val permissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val needed = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= 33) needed += Manifest.permission.POST_NOTIFICATIONS
        permissionLauncher.launch(needed.toTypedArray())
        handleIntent(intent)
        setContent {
            WalkieTheme {
                LaunchedEffect(Unit) { model.bootstrap() }
                WalkieRoot(model)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        model.onForeground()
    }

    override fun onPause() {
        super.onPause()
        model.onBackground()
    }

    private fun handleIntent(intent: Intent?) {
        val fromUserId = intent?.getStringExtra(EXTRA_FROM_USER_ID).orEmpty()
        val clipId = intent?.getStringExtra(EXTRA_CLIP_ID).orEmpty()
        if (fromUserId.isNotBlank() || clipId.isNotBlank()) {
            model.openFromNotification(fromUserId, clipId)
        }
    }

    companion object {
        const val EXTRA_FROM_USER_ID = "fromUserId"
        const val EXTRA_CLIP_ID = "clipId"
    }
}

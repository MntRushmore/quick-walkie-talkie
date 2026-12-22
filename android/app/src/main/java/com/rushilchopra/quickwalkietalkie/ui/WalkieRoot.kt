package com.rushilchopra.quickwalkietalkie.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.rushilchopra.quickwalkietalkie.WalkieViewModel

@Composable
fun WalkieRoot(model: WalkieViewModel) {
    var showSettings by remember { mutableStateOf(false) }
    var showInvite by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize().background(WalkieBackground)) {
        if (model.isSignedIn) {
            HomeScreen(
                model = model,
                onInvite = { showInvite = true },
                onSettings = { showSettings = true },
            )
        } else {
            AuthScreen(model)
        }

        model.statusMessage?.let { status ->
            Text(
                status,
                color = WalkieAccent,
                modifier = Modifier.align(Alignment.TopCenter).padding(top = 18.dp),
            )
        }
    }

    if (showInvite) InviteSheet(model) { showInvite = false }
    if (showSettings) SettingsSheet(model) { showSettings = false }

    model.errorMessage?.let { message ->
        AlertDialog(
            onDismissRequest = { model.errorMessage = null },
            confirmButton = { TextButton(onClick = { model.errorMessage = null }) { Text("OK") } },
            title = { Text("Quick Walkie Talkie") },
            text = { Text(message) },
        )
    }
}

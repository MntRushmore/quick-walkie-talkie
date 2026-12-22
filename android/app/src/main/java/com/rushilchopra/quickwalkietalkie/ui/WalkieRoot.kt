package com.rushilchopra.quickwalkietalkie.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rushilchopra.quickwalkietalkie.WalkieViewModel

@Composable
fun WalkieRoot(model: WalkieViewModel) {
    var showSettings by remember { mutableStateOf(false) }
    var showInvite by remember { mutableStateOf(false) }
    var showHistory by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize().background(WalkieBackground)) {
        if (model.isSignedIn) {
            if (model.showOnboarding) {
                Column(Modifier.fillMaxSize().padding(24.dp)) {
                    Text("Welcome", color = Color.White, fontSize = 32.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(12.dp))
                    Text("Hold to talk. Invite a friend from Contacts, text them the download link, and wait for Accept.", color = WalkieMuted)
                    Spacer(Modifier.height(12.dp))
                    Text("Missed walkies stay in History. You get a notification as soon as a friend sends a message.", color = WalkieMuted)
                    Spacer(Modifier.height(24.dp))
                    Button(
                        onClick = { model.finishOnboarding() },
                        colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent, contentColor = Color.Black),
                    ) { Text("Start talking") }
                }
            } else {
                HomeScreen(
                    model = model,
                    onInvite = { showInvite = true },
                    onSettings = { showSettings = true },
                    onHistory = { showHistory = true },
                )
            }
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
    if (showHistory) HistorySheet(model) { showHistory = false }

    model.errorMessage?.let { message ->
        AlertDialog(
            onDismissRequest = { model.errorMessage = null },
            confirmButton = { TextButton(onClick = { model.errorMessage = null }) { Text("OK") } },
            title = { Text("Quick Walkie Talkie") },
            text = { Text(message) },
        )
    }
}

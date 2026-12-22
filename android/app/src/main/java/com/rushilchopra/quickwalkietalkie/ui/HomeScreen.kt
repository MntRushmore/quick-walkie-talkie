package com.rushilchopra.quickwalkietalkie.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rushilchopra.quickwalkietalkie.WalkieViewModel
import com.rushilchopra.quickwalkietalkie.data.Contact
import kotlinx.coroutines.delay

@Composable
fun HomeScreen(model: WalkieViewModel, onInvite: () -> Unit, onSettings: () -> Unit, onHistory: () -> Unit) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(model.isRecording) {
        while (model.isRecording) {
            now = System.currentTimeMillis()
            delay(200)
        }
    }

    Column(
        Modifier.fillMaxSize().padding(18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onInvite, modifier = Modifier.clip(CircleShape).background(WalkieCard)) {
                Icon(Icons.Default.Add, contentDescription = "Invite", tint = Color.White)
            }
            Spacer(Modifier.weight(1f))
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("Quick Walkie Talkie", color = Color.White, fontWeight = FontWeight.Bold)
                Text(if (model.realtimeConnected) "Live" else "Connecting…", color = WalkieMuted, fontSize = 12.sp)
            }
            Spacer(Modifier.weight(1f))
            IconButton(onClick = onSettings, modifier = Modifier.clip(CircleShape).background(WalkieCard)) {
                Icon(Icons.Default.Settings, contentDescription = "Settings", tint = Color.White)
            }
        }

        Spacer(Modifier.height(16.dp))
        model.incomingInvites.firstOrNull()?.let { invite ->
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(WalkieCard).padding(16.dp),
            ) {
                Text("${invite.from?.displayName ?: invite.phone} invited you", color = Color.White, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(
                        onClick = { model.accept(invite) },
                        colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent, contentColor = Color.Black),
                        modifier = Modifier.weight(1f),
                    ) { Text("Accept") }
                    Button(
                        onClick = { model.decline(invite) },
                        colors = ButtonDefaults.buttonColors(containerColor = WalkieDanger, contentColor = Color.White),
                        modifier = Modifier.weight(1f),
                    ) { Text("Decline") }
                }
            }
            Spacer(Modifier.height(16.dp))
        } ?: model.inbox.firstOrNull()?.let { clip ->
            Button(
                onClick = { model.playClip(clip) },
                colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent.copy(alpha = 0.18f), contentColor = WalkieAccent),
                modifier = Modifier.fillMaxWidth(),
            ) { Text("Play missed walkie") }
            Spacer(Modifier.height(16.dp))
        }

        if (model.carouselContacts.isEmpty()) {
            Spacer(Modifier.height(40.dp))
            Text("No contacts yet", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 22.sp)
            Text("Tap + to invite someone. They must Accept before you can talk.", color = WalkieMuted)
        } else {
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                contentPadding = PaddingValues(horizontal = 8.dp),
            ) {
                items(model.carouselContacts, key = { it.id }) { contact ->
                    Avatar(contact, selected = contact.id == model.selectedContactId) {
                        model.selectContact(contact.id)
                    }
                }
            }

            Spacer(Modifier.height(18.dp))
            Text(model.selectedContact?.displayName ?: "Walkie", color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold)
            Text(
                when {
                    model.isRecording -> "Release to send"
                    model.selectedContact?.online == true -> "Online"
                    else -> "Offline · clip if needed"
                },
                color = if (model.isRecording) WalkieAccent else WalkieMuted,
            )
            Row {
                TextButton(onClick = onHistory) { Text("History") }
                model.selectedContact?.let { contact ->
                    TextButton(onClick = { model.setMuted(contact, !contact.muted) }) {
                        Text(if (contact.muted) "Unmute" else "Mute")
                    }
                    TextButton(onClick = { model.setFavorite(contact) }) { Text("Favorite") }
                }
            }

            Spacer(Modifier.weight(1f))
            HoldButton(model, now)
            Spacer(Modifier.height(12.dp))
            Text(
                when {
                    model.incomingFrom != null -> "${model.incomingFrom} is talking"
                    model.lastSendStatus != null -> model.lastSendStatus!!
                    model.inbox.isNotEmpty() -> "Walkie clip ready"
                    else -> "Hold the button to talk"
                },
                color = WalkieMuted,
            )
            Spacer(Modifier.weight(1f))
        }
    }
}

@Composable
private fun Avatar(contact: Contact, selected: Boolean, onClick: () -> Unit) {
    val size = if (selected) 76.dp else 58.dp
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable(onClick = onClick)) {
        Box(
            Modifier
                .size(size)
                .clip(CircleShape)
                .background(if (selected) WalkieAccent.copy(alpha = 0.2f) else WalkieCard)
                .border(if (selected) 3.dp else 1.dp, if (selected) WalkieAccent else Color.White.copy(alpha = 0.12f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Text(initials(contact), color = if (selected) Color.White else WalkieMuted, fontWeight = FontWeight.Bold)
            if (contact.unreadCount > 0) {
                Box(
                    Modifier.align(Alignment.TopEnd).size(16.dp).clip(CircleShape).background(WalkieWarning),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("${contact.unreadCount.coerceAtMost(9)}", color = Color.Black, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        Text(contact.displayName, color = Color.White, fontSize = 12.sp, maxLines = 1)
    }
}

@Composable
private fun HoldButton(model: WalkieViewModel, now: Long) {
    val elapsed = if (model.isRecording) ((now - model.recordingStartedAt) / 1000).toInt() else 0
    Box(
        Modifier
            .size(188.dp)
            .clip(CircleShape)
            .background(if (model.isRecording) WalkieAccent else WalkieCard)
            .border(4.dp, WalkieAccent.copy(alpha = if (model.isRecording) 0.8f else 0.25f), CircleShape)
            .pointerInput(model.selectedContactId) {
                detectTapGestures(
                    onPress = {
                        model.startTalk()
                        try {
                            tryAwaitRelease()
                        } finally {
                            model.finishTalk()
                        }
                    },
                )
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(Icons.Default.Mic, contentDescription = null, tint = if (model.isRecording) Color.Black else Color.White, modifier = Modifier.size(42.dp))
            Spacer(Modifier.height(8.dp))
            Text(
                if (model.isRecording) "LIVE  %d:%02d".format(elapsed / 60, elapsed % 60) else "HOLD TO TALK",
                color = if (model.isRecording) Color.Black else Color.White,
                fontWeight = FontWeight.Bold,
            )
        }
    }
}

private fun initials(contact: Contact): String {
    val letters = contact.displayName.split(" ").mapNotNull { it.firstOrNull() }.take(2)
    return if (letters.isEmpty()) "?" else letters.joinToString("").uppercase()
}

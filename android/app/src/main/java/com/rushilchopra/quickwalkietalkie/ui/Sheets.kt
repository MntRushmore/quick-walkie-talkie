package com.rushilchopra.quickwalkietalkie.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.rushilchopra.quickwalkietalkie.WalkieViewModel
import com.rushilchopra.quickwalkietalkie.data.ContactsLoader
import com.rushilchopra.quickwalkietalkie.data.PhoneContact
import com.rushilchopra.quickwalkietalkie.data.PhoneNumber
import kotlinx.coroutines.launch

@Composable
fun InviteSheet(model: WalkieViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var typed by remember { mutableStateOf("") }
    var contacts by remember { mutableStateOf<List<PhoneContact>>(emptyList()) }
    var denied by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        denied = !granted
        if (granted) contacts = ContactsLoader.load(context)
    }

    LaunchedEffect(Unit) {
        val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
        if (granted) contacts = ContactsLoader.load(context) else permission.launch(Manifest.permission.READ_CONTACTS)
    }

    LaunchedEffect(model.pendingSms) {
        val draft = model.pendingSms ?: return@LaunchedEffect
        val intent = Intent(Intent.ACTION_SENDTO).apply {
            data = Uri.parse("smsto:${draft.first}")
            putExtra("sms_body", draft.second)
        }
        runCatching { context.startActivity(intent) }
        model.pendingSms = null
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        title = { Text("Invite") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(value = typed, onValueChange = { typed = it }, label = { Text("Phone number") }, modifier = Modifier.fillMaxWidth())
                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = { scope.launch { if (model.sendInvite(typed)) typed = "" } },
                    colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent, contentColor = Color.Black),
                ) { Text("Send invite") }
                Spacer(Modifier.height(8.dp))
                Text("Pick a contact to send the invite, then Messages opens with the download link. They must Accept before you can talk.", color = WalkieMuted)
                Spacer(Modifier.height(12.dp))
                if (denied) Text("Contacts access is off. You can still type a number.", color = WalkieMuted)
                contacts.take(40).forEach { contact ->
                    TextButton(onClick = { scope.launch { model.sendInvite(contact.phone) } }, modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.fillMaxWidth()) {
                            Text(contact.name, color = Color.White)
                            Text(PhoneNumber.pretty(contact.phone), color = WalkieMuted)
                        }
                    }
                }
            }
        },
    )
}

@Composable
fun HistorySheet(model: WalkieViewModel, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        title = { Text(model.selectedContact?.displayName ?: "History") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (model.history.isEmpty()) Text("No walkie messages yet.", color = WalkieMuted)
                model.history.forEach { clip ->
                    TextButton(onClick = { model.playClip(clip) }, modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.fillMaxWidth()) {
                            Text(if (clip.fromUserId == model.user?.id) "You" else model.selectedContact?.displayName ?: "Friend", color = Color.White)
                            val receipt = when {
                                clip.fromUserId == model.user?.id && clip.playedAt != null -> "Listened"
                                clip.fromUserId == model.user?.id && clip.deliveredAt != null -> "Delivered"
                                clip.fromUserId == model.user?.id -> "Sent"
                                clip.playedAt != null -> "Played"
                                else -> "Missed · tap to play"
                            }
                            Text(receipt, color = WalkieMuted)
                        }
                    }
                }
            }
        },
    )
}

@Composable
fun SettingsSheet(model: WalkieViewModel, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf(model.user?.displayName.orEmpty()) }
    var confirmDelete by remember { mutableStateOf(false) }
    var nickname by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        title = { Text("Settings") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Display name") }, modifier = Modifier.fillMaxWidth())
                TextButton(onClick = { model.saveDisplayName(name) }) { Text("Save name") }
                model.user?.phone?.let { Text("Phone  ${PhoneNumber.pretty(it)}", color = WalkieMuted) }
                Spacer(Modifier.height(8.dp))
                TextButton(onClick = { model.toggleSound() }) { Text(if (model.soundEnabled) "Sounds on" else "Sounds off") }
                TextButton(onClick = { model.toggleHaptics() }) { Text(if (model.hapticsEnabled) "Haptics on" else "Haptics off") }
                model.selectedContact?.let { contact ->
                    Spacer(Modifier.height(8.dp))
                    OutlinedTextField(value = nickname, onValueChange = { nickname = it }, label = { Text("Nickname for ${contact.displayName}") }, modifier = Modifier.fillMaxWidth())
                    TextButton(onClick = { model.setNickname(contact, nickname) }) { Text("Save nickname") }
                }
                Spacer(Modifier.height(8.dp))
                model.contacts.forEach { contact ->
                    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                        Text(contact.displayName, color = Color.White, modifier = Modifier.weight(1f))
                        TextButton(onClick = { model.remove(contact) }) { Text("Remove") }
                        TextButton(onClick = { model.block(contact) }) { Text("Block", color = WalkieDanger) }
                    }
                }
                if (model.outgoingInvites.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    Text("Waiting for Accept", color = WalkieMuted)
                    model.outgoingInvites.forEach { Text(it.to?.displayName ?: it.phone, color = Color.White) }
                }
                Spacer(Modifier.height(8.dp))
                TextButton(onClick = { model.signOut(); onDismiss() }) { Text("Sign Out") }
                TextButton(onClick = { confirmDelete = true }) { Text("Delete Account", color = WalkieDanger) }
            }
        },
    )

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            confirmButton = {
                TextButton(onClick = {
                    model.deleteAccount()
                    confirmDelete = false
                    onDismiss()
                }) { Text("Delete Account", color = WalkieDanger) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
            title = { Text("Delete account?") },
        )
    }
}

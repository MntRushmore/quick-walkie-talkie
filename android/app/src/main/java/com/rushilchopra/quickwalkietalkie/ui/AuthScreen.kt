package com.rushilchopra.quickwalkietalkie.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rushilchopra.quickwalkietalkie.WalkieViewModel
import kotlinx.coroutines.launch

@Composable
fun AuthScreen(model: WalkieViewModel) {
    var phone by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var normalized by remember { mutableStateOf("") }
    var hinted by remember { mutableStateOf<String?>(null) }
    var awaiting by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text("Quick Walkie Talkie", fontSize = 32.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Spacer(Modifier.height(8.dp))
        Text("Hold to talk with friends on iPhone, Watch, and Android", color = WalkieMuted)
        Spacer(Modifier.height(28.dp))
        Button(
            onClick = { scope.launch { model.signInGoogle(context) } },
            modifier = Modifier.fillMaxWidth().height(52.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
            shape = RoundedCornerShape(16.dp),
        ) { Text("Sign in with Google") }
        Spacer(Modifier.height(16.dp))
        if (!awaiting) {
            OutlinedTextField(
                value = phone,
                onValueChange = { phone = it },
                label = { Text("Phone number") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )
            Spacer(Modifier.height(12.dp))
            Button(
                onClick = {
                    scope.launch {
                        model.startPhoneSignIn(context as? android.app.Activity, phone)?.let {
                            normalized = it.first
                            hinted = it.second
                            awaiting = !it.third
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent, contentColor = Color.Black),
                shape = RoundedCornerShape(16.dp),
            ) { Text("Send code") }
        } else {
            Text("Code sent to $normalized", color = WalkieMuted)
            Spacer(Modifier.height(12.dp))
            OutlinedTextField(
                value = code,
                onValueChange = { code = it.filter(Char::isDigit).take(6) },
                label = { Text("6-digit code") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )
            hinted?.let {
                Spacer(Modifier.height(8.dp))
                Text("Dev code $it", color = WalkieWarning)
            }
            Spacer(Modifier.height(12.dp))
            Button(
                onClick = { scope.launch { model.verifyPhoneCode(normalized, code) } },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(containerColor = WalkieAccent, contentColor = Color.Black),
                shape = RoundedCornerShape(16.dp),
            ) { Text("Verify") }
            TextButton(onClick = { awaiting = false; code = "" }) { Text("Use a different number") }
        }
    }
}

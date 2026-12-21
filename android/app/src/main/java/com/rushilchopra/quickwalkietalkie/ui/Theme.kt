package com.rushilchopra.quickwalkietalkie.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val WalkieBackground = Color(0xFF05080A)
val WalkieCard = Color(0xFF141A21)
val WalkieAccent = Color(0xFF3DFFB0)
val WalkieDanger = Color(0xFFFF4D4D)
val WalkieMuted = Color(0xFF8C99A8)
val WalkieWarning = Color(0xFFFFB833)

private val scheme = darkColorScheme(
    primary = WalkieAccent,
    background = WalkieBackground,
    surface = WalkieCard,
    onPrimary = Color.Black,
    onBackground = Color.White,
    onSurface = Color.White,
    error = WalkieDanger,
)

@Composable
fun WalkieTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme, content = content)
}

package com.rushilchopra.quickwalkietalkie.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File

class AudioEngine(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private var output: File? = null
    private var startedAt = 0L

    val isRecording: Boolean get() = recorder != null

    fun startRecording() {
        stopPlayback()
        val file = File(context.cacheDir, "qwt-${System.currentTimeMillis()}.m4a")
        val mediaRecorder = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
        mediaRecorder.setAudioSource(MediaRecorder.AudioSource.MIC)
        mediaRecorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        mediaRecorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
        mediaRecorder.setAudioSamplingRate(22_050)
        mediaRecorder.setAudioChannels(1)
        mediaRecorder.setAudioEncodingBitRate(64_000)
        mediaRecorder.setOutputFile(file.absolutePath)
        mediaRecorder.setMaxDuration(20_000)
        mediaRecorder.prepare()
        mediaRecorder.start()
        recorder = mediaRecorder
        output = file
        startedAt = System.currentTimeMillis()
    }

    fun stopRecording(): Pair<ByteArray, Int>? {
        val mediaRecorder = recorder ?: return null
        recorder = null
        return try {
            mediaRecorder.stop()
            mediaRecorder.release()
            val file = output ?: return null
            val bytes = file.readBytes()
            val duration = (System.currentTimeMillis() - startedAt).toInt().coerceAtLeast(200)
            file.delete()
            bytes to duration
        } catch (_: Exception) {
            runCatching { mediaRecorder.release() }
            null
        }
    }

    fun play(bytes: ByteArray) {
        stopPlayback()
        val file = File(context.cacheDir, "qwt-play-${System.currentTimeMillis()}.m4a")
        file.writeBytes(bytes)
        val mediaPlayer = MediaPlayer()
        mediaPlayer.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build(),
        )
        mediaPlayer.setDataSource(file.absolutePath)
        mediaPlayer.setOnCompletionListener {
            it.release()
            file.delete()
            if (player === it) player = null
        }
        mediaPlayer.prepare()
        mediaPlayer.start()
        player = mediaPlayer
    }

    fun stopPlayback() {
        player?.runCatching {
            stop()
            release()
        }
        player = null
    }
}

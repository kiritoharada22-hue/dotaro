package app.tempo.tempo

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaPlayer
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Native Android Focus Audio Engine:
 * 1. Offline generative Ambient soundscapes (`rain`, `brown`, `drone`) via AudioTrack,
 *    using a monotonic generation token so rapid mode switches NEVER leak overlapping threads.
 * 2. 24/7 Commercial-Free Focus Radio & Direct Stream / Local File player via MediaPlayer,
 *    emitting true asynchronous prepared/error/paused states back to Flutter.
 */
object DotaroAudioEngine {
    private val ambientGeneration = AtomicLong(0L)
    @Volatile private var activeAmbientMode: String? = null
    @Volatile private var ambientVolume: Float = 0.55f

    private var mediaPlayer: MediaPlayer? = null
    private val streamGeneration = AtomicLong(0L)
    @Volatile private var streamVolume: Float = 0.72f
    @Volatile var onStreamStateChanged: ((String) -> Unit)? = null

    fun startAmbient(mode: String, volume: Double) {
        ambientVolume = volume.toFloat().coerceIn(0f, 1f)
        if (activeAmbientMode == mode && ambientGeneration.get() > 0L) {
            return
        }
        val myGen = ambientGeneration.incrementAndGet()
        activeAmbientMode = mode

        val thread = Thread {
            val sampleRate = 22050
            val minBuf = AudioTrack.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_OUT_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            ).coerceAtLeast(4096)

            val track = try {
                AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(sampleRate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(minBuf)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()
            } catch (_: Throwable) {
                return@Thread
            }

            val samples = ShortArray(2048)
            val rng = Random(42)
            var noiseState = 0.0
            var p1 = 0.0
            var p2 = 0.0
            var p3 = 0.0
            val twoPi = 2.0 * PI
            val inc1 = twoPi * 110.0 / sampleRate
            val inc2 = twoPi * 164.81 / sampleRate
            val inc3 = twoPi * 220.0 / sampleRate

            try {
                if (ambientGeneration.get() != myGen) return@Thread
                track.play()
                while (ambientGeneration.get() == myGen) {
                    val gain = (ambientVolume * 0.24f).coerceIn(0f, 0.35f)
                    for (i in samples.indices) {
                        val s = when (mode) {
                            "drone" -> {
                                val v = 0.45 * sin(p1) + 0.30 * sin(p2) + 0.20 * sin(p3)
                                p1 = (p1 + inc1) % twoPi
                                p2 = (p2 + inc2) % twoPi
                                p3 = (p3 + inc3) % twoPi
                                v * 0.55
                            }
                            "brown" -> {
                                val w = rng.nextDouble(-1.0, 1.0)
                                noiseState = (noiseState + 0.02 * w) / 1.02
                                max(-1.0, min(1.0, noiseState * 3.0))
                            }
                            else -> {
                                val w = rng.nextDouble(-1.0, 1.0)
                                noiseState = 0.86 * noiseState + 0.14 * w
                                max(-1.0, min(1.0, noiseState * 1.15))
                            }
                        }
                        samples[i] = (s * gain * Short.MAX_VALUE).toInt()
                            .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                            .toShort()
                    }
                    if (ambientGeneration.get() != myGen) break
                    track.write(samples, 0, samples.size)
                }
            } catch (_: Throwable) {
            } finally {
                try {
                    track.stop()
                    track.release()
                } catch (_: Throwable) {}
            }
        }
        thread.isDaemon = true
        thread.start()
    }

    fun setAmbientVolume(volume: Double) {
        ambientVolume = volume.toFloat().coerceIn(0f, 1f)
    }

    fun stopAmbient() {
        ambientGeneration.incrementAndGet()
        activeAmbientMode = null
    }

    fun playStream(url: String, volume: Double): Boolean {
        stopStream()
        val myGen = streamGeneration.incrementAndGet()
        streamVolume = volume.toFloat().coerceIn(0f, 1f)
        return try {
            val mp = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                setDataSource(url)
                setVolume(streamVolume, streamVolume)
                setOnPreparedListener { player ->
                    if (streamGeneration.get() != myGen) {
                        try { player.release() } catch (_: Throwable) {}
                        return@setOnPreparedListener
                    }
                    try {
                        player.start()
                        onStreamStateChanged?.invoke("playing")
                    } catch (_: Throwable) {
                        onStreamStateChanged?.invoke("error")
                    }
                }
                setOnErrorListener { player, _, _ ->
                    if (streamGeneration.get() == myGen) {
                        onStreamStateChanged?.invoke("error")
                        mediaPlayer = null
                    }
                    try { player.release() } catch (_: Throwable) {}
                    true
                }
                setOnCompletionListener {
                    if (streamGeneration.get() == myGen) {
                        onStreamStateChanged?.invoke("paused")
                    }
                }
                prepareAsync()
            }
            mediaPlayer = mp
            true
        } catch (_: Throwable) {
            onStreamStateChanged?.invoke("error")
            false
        }
    }

    fun setStreamVolume(volume: Double) {
        streamVolume = volume.toFloat().coerceIn(0f, 1f)
        try {
            mediaPlayer?.setVolume(streamVolume, streamVolume)
        } catch (_: Throwable) {}
    }

    fun stopStream() {
        streamGeneration.incrementAndGet()
        try {
            mediaPlayer?.stop()
        } catch (_: Throwable) {}
        try {
            mediaPlayer?.release()
        } catch (_: Throwable) {}
        mediaPlayer = null
    }
}

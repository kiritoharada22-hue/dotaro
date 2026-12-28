package app.tempo.tempo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Native Android Focus & Music Audio Engine:
 * 1. Offline generative Ambient soundscapes (`rain`, `brown`, `drone`) via AudioTrack,
 *    using an atomic generation token so mode switches NEVER leak overlapping threads.
 * 2. Spotify-style Lock Screen & Notification Media Player via MediaPlayer + Android MediaSession
 *    + AudioFocus + MediaStyle Lock Screen Notification (artwork, Play/Pause/Prev/Next/Stop).
 */
object DotaroAudioEngine {
    internal const val MEDIA_CHANNEL_ID = "dotaro_media_player_v31"
    internal const val MEDIA_NOTIF_ID = 774201
    private const val ACTION_PLAY_PAUSE = "app.dotaro.media.PLAY_PAUSE"
    private const val ACTION_NEXT = "app.dotaro.media.NEXT"
    private const val ACTION_PREV = "app.dotaro.media.PREV"
    private const val ACTION_STOP = "app.dotaro.media.STOP"

    private val ambientGeneration = AtomicLong(0L)
    @Volatile private var activeAmbientMode: String? = null
    @Volatile private var ambientVolume: Float = 0.55f

    private var mediaPlayer: MediaPlayer? = null
    private val streamGeneration = AtomicLong(0L)
    @Volatile private var streamVolume: Float = 0.72f
    @Volatile private var isPrepared: Boolean = false
    @Volatile private var isStreamPlaying: Boolean = false
    @Volatile var onStreamStateChanged: ((String) -> Unit)? = null
    @Volatile var onRemoteCommand: ((String) -> Unit)? = null
    @Volatile var onPositionUpdate: ((Double, Double) -> Unit)? = null

    private var appContext: Context? = null
    private var mediaSession: MediaSession? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var receiverRegistered = false
    private var currentTitle = "Dotaro Audio"
    private var currentArtist = "Dotaro Focus Studio"
    private var currentDurationSec = 0.0
    private var currentHasQueue = false
    @Volatile private var currentArtwork: Bitmap? = null
    @Volatile private var resumeOnAudioFocusGain: Boolean = false

    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> {
                resumeOnAudioFocusGain = false
                if (isStreamPlaying) {
                    mainHandler.post { pauseStream() }
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                if (isStreamPlaying) {
                    resumeOnAudioFocusGain = true
                    mainHandler.post { pauseStream(keepTransientResume = true) }
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                try {
                    mediaPlayer?.setVolume(streamVolume * 0.25f, streamVolume * 0.25f)
                } catch (_: Throwable) {}
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                try {
                    mediaPlayer?.setVolume(streamVolume, streamVolume)
                } catch (_: Throwable) {}
                if (resumeOnAudioFocusGain) {
                    resumeOnAudioFocusGain = false
                    mainHandler.post { resumeStream() }
                }
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val positionTicker = object : Runnable {
        override fun run() {
            val mp = mediaPlayer ?: return
            if (!isPrepared) return
            try {
                if (mp.isPlaying) {
                    val pos = mp.currentPosition / 1000.0
                    val dur = if (mp.duration > 0) mp.duration / 1000.0 else currentDurationSec
                    onPositionUpdate?.invoke(pos, dur)
                    updateMediaSessionState(true, mp.currentPosition.toLong())
                }
            } catch (_: Throwable) {}
            mainHandler.postDelayed(this, 1000L)
        }
    }

    private val actionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                ACTION_PLAY_PAUSE -> {
                    if (isStreamPlaying) pauseStream() else resumeStream()
                }
                ACTION_NEXT -> onRemoteCommand?.invoke("next")
                ACTION_PREV -> onRemoteCommand?.invoke("previous")
                ACTION_STOP -> {
                    stopStream()
                    onStreamStateChanged?.invoke("stopped")
                }
            }
        }
    }

    fun init(context: Context) {
        val ctx = context.applicationContext
        appContext = ctx
        ensureMediaChannel(ctx)
        if (!receiverRegistered) {
            receiverRegistered = true
            val filter = IntentFilter().apply {
                addAction(ACTION_PLAY_PAUSE)
                addAction(ACTION_NEXT)
                addAction(ACTION_PREV)
                addAction(ACTION_STOP)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    ctx.registerReceiver(actionReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    @Suppress("DEPRECATION")
                    ctx.registerReceiver(actionReceiver, filter)
                }
            } catch (_: Throwable) {}
        }
        if (mediaSession == null) {
            mediaSession = MediaSession(ctx, "DotaroMediaSession").apply {
                setCallback(object : MediaSession.Callback() {
                    override fun onPlay() { resumeStream() }
                    override fun onPause() { pauseStream() }
                    override fun onSkipToNext() { onRemoteCommand?.invoke("next") }
                    override fun onSkipToPrevious() { onRemoteCommand?.invoke("previous") }
                    override fun onSeekTo(pos: Long) { seekStream(pos / 1000.0) }
                    override fun onStop() {
                        stopStream()
                        onStreamStateChanged?.invoke("stopped")
                    }
                })
            }
        }
    }

    private fun requestMusicAudioFocus() {
        val ctx = appContext ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    .setOnAudioFocusChangeListener(audioFocusListener)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    audioFocusListener,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN
                )
            }
        } catch (_: Throwable) {}
    }

    private fun abandonMusicAudioFocus() {
        val ctx = appContext ?: return
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(audioFocusListener)
            }
        } catch (_: Throwable) {}
    }

    private fun ensureMediaChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val channel = NotificationChannel(
                MEDIA_CHANNEL_ID,
                "Dotaro Now Playing",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Lock screen & notification music controls"
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(channel)
        }
    }

    private fun updateMediaSessionState(playing: Boolean, positionMs: Long) {
        val session = mediaSession ?: return
        var actions = PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_STOP
        if (currentHasQueue) {
            actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        }
        if (currentDurationSec > 1.0) {
            actions = actions or PlaybackState.ACTION_SEEK_TO
        }
        val state = PlaybackState.Builder()
            .setActions(actions)
            .setState(
                if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                positionMs,
                if (playing) 1.0f else 0.0f
            )
            .build()
        session.setPlaybackState(state)
        session.isActive = true
    }

    internal fun buildCurrentNotification(
        ctx: Context,
        requirePlaying: Boolean = false,
    ): Notification? {
        val session = mediaSession ?: return null
        if (!isPrepared || mediaPlayer == null) return null
        if (requirePlaying && !isStreamPlaying) return null
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openIntent = PendingIntent.getActivity(ctx, 10, Intent(ctx, MainActivity::class.java), flags)
        val prevPi = PendingIntent.getBroadcast(ctx, 11, Intent(ACTION_PREV).setPackage(ctx.packageName), flags)
        val togglePi = PendingIntent.getBroadcast(ctx, 12, Intent(ACTION_PLAY_PAUSE).setPackage(ctx.packageName), flags)
        val nextPi = PendingIntent.getBroadcast(ctx, 13, Intent(ACTION_NEXT).setPackage(ctx.packageName), flags)
        val stopPi = PendingIntent.getBroadcast(ctx, 14, Intent(ACTION_STOP).setPackage(ctx.packageName), flags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(ctx, MEDIA_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(ctx)
        }
        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(currentTitle)
            .setContentText(currentArtist)
            .setContentIntent(openIntent)
            .setOngoing(isStreamPlaying)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        if (currentHasQueue) {
            builder
                .setStyle(
                    Notification.MediaStyle()
                        .setMediaSession(session.sessionToken)
                        .setShowActionsInCompactView(0, 1, 2)
                )
                .addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_media_previous,
                        "Previous",
                        prevPi
                    ).build()
                )
                .addAction(
                    Notification.Action.Builder(
                        if (isStreamPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                        if (isStreamPlaying) "Pause" else "Play",
                        togglePi
                    ).build()
                )
                .addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_media_next,
                        "Next",
                        nextPi
                    ).build()
                )
        } else {
            builder
                .setStyle(
                    Notification.MediaStyle()
                        .setMediaSession(session.sessionToken)
                        .setShowActionsInCompactView(0, 1)
                )
                .addAction(
                    Notification.Action.Builder(
                        if (isStreamPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                        if (isStreamPlaying) "Pause" else "Play",
                        togglePi
                    ).build()
                )
                .addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_menu_close_clear_cancel,
                        "Stop",
                        stopPi
                    ).build()
                )
        }

        currentArtwork?.let { builder.setLargeIcon(it) }
        return builder.build()
    }

    private fun updateMediaMetadataAndNotification() {
        val ctx = appContext ?: return
        val session = mediaSession ?: return
        val metaBuilder = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, currentTitle)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, currentArtist)
        if (currentDurationSec > 1.0) {
            metaBuilder.putLong(MediaMetadata.METADATA_KEY_DURATION, (currentDurationSec * 1000.0).toLong())
        }
        currentArtwork?.let {
            metaBuilder.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, it)
        }
        session.setMetadata(metaBuilder.build())

        val notif = buildCurrentNotification(ctx) ?: return
        if (isStreamPlaying) {
            DotaroMediaService.syncForeground(ctx)
        } else {
            DotaroMediaService.stop(ctx)
        }
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        try {
            nm.notify(MEDIA_NOTIF_ID, notif)
        } catch (_: Throwable) {}
    }

    private fun cancelMediaNotification() {
        val ctx = appContext ?: return
        DotaroMediaService.stop(ctx)
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        try { nm?.cancel(MEDIA_NOTIF_ID) } catch (_: Throwable) {}
        mediaSession?.isActive = false
    }

    private fun fetchDownsampledArtwork(urlStr: String): Bitmap? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as? HttpURLConnection)?.apply {
                connectTimeout = 8000
                readTimeout = 8000
                instanceFollowRedirects = true
            }
            val bytes = conn?.inputStream?.use { it.readBytes() } ?: return null
            if (bytes.isEmpty()) return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            var sample = 1
            val longest = max(bounds.outWidth, bounds.outHeight)
            while (longest / sample > 320) {
                sample *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        } catch (_: Throwable) {
            null
        } finally {
            try { conn?.disconnect() } catch (_: Throwable) {}
        }
    }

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

    fun playStream(
        url: String,
        title: String,
        artist: String,
        artworkUrl: String?,
        durationSeconds: Double,
        hasQueue: Boolean,
        volume: Double,
        authHeader: String? = null
    ): Boolean {
        stopStream()
        val myGen = streamGeneration.incrementAndGet()
        streamVolume = volume.toFloat().coerceIn(0f, 1f)
        currentTitle = title.ifBlank { "Dotaro Audio" }
        currentArtist = artist.ifBlank { "Dotaro Focus Studio" }
        currentDurationSec = durationSeconds.coerceAtLeast(0.0)
        currentHasQueue = hasQueue
        currentArtwork = null
        isPrepared = false

        if (!artworkUrl.isNullOrBlank()) {
            Thread {
                val bmp = fetchDownsampledArtwork(artworkUrl)
                if (bmp != null && streamGeneration.get() == myGen) {
                    currentArtwork = bmp
                    // Only push notification if stream is already prepared so we never flash
                    // a fake PAUSED card while the track is still buffering!
                    if (isPrepared) {
                        mainHandler.post { updateMediaMetadataAndNotification() }
                    }
                }
            }.apply { isDaemon = true; start() }
        }

        requestMusicAudioFocus()

        return try {
            val mp = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                val ctx = appContext
                if (ctx != null && (url.startsWith("http://") || url.startsWith("https://"))) {
                    val headers = mutableMapOf(
                        "User-Agent" to "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
                    )
                    if (!authHeader.isNullOrBlank()) {
                        headers["Authorization"] = authHeader
                    }
                    setDataSource(ctx, Uri.parse(url), headers)
                } else {
                    setDataSource(url)
                }
                setVolume(streamVolume, streamVolume)
                setOnPreparedListener { player ->
                    if (streamGeneration.get() != myGen) {
                        try { player.release() } catch (_: Throwable) {}
                        return@setOnPreparedListener
                    }
                    try {
                        isPrepared = true
                        if (player.duration > 0) {
                            currentDurationSec = player.duration / 1000.0
                        }
                        player.start()
                        isStreamPlaying = true
                        updateMediaSessionState(true, 0L)
                        updateMediaMetadataAndNotification()
                        mainHandler.removeCallbacks(positionTicker)
                        mainHandler.postDelayed(positionTicker, 1000L)
                        onStreamStateChanged?.invoke("playing")
                    } catch (_: Throwable) {
                        isPrepared = false
                        onStreamStateChanged?.invoke("error")
                    }
                }
                setOnErrorListener { player, _, _ ->
                    if (streamGeneration.get() == myGen) {
                        isPrepared = false
                        isStreamPlaying = false
                        cancelMediaNotification()
                        abandonMusicAudioFocus()
                        onStreamStateChanged?.invoke("error")
                        mediaPlayer = null
                    }
                    try { player.release() } catch (_: Throwable) {}
                    true
                }
                setOnCompletionListener {
                    if (streamGeneration.get() == myGen) {
                        isStreamPlaying = false
                        resumeOnAudioFocusGain = false
                        updateMediaSessionState(false, 0L)
                        updateMediaMetadataAndNotification()
                        onStreamStateChanged?.invoke("ended")
                    }
                }
                prepareAsync()
            }
            mediaPlayer = mp
            true
        } catch (_: Throwable) {
            isPrepared = false
            abandonMusicAudioFocus()
            onStreamStateChanged?.invoke("error")
            false
        }
    }

    fun pauseStream(keepTransientResume: Boolean = false) {
        val mp = mediaPlayer ?: return
        if (!isPrepared) return
        if (!keepTransientResume) {
            resumeOnAudioFocusGain = false
        }
        try {
            if (mp.isPlaying) mp.pause()
            isStreamPlaying = false
            val pos = mp.currentPosition.toLong()
            updateMediaSessionState(false, pos)
            updateMediaMetadataAndNotification()
            onStreamStateChanged?.invoke("paused")
        } catch (_: Throwable) {}
    }

    fun resumeStream() {
        val mp = mediaPlayer ?: return
        if (!isPrepared) return
        resumeOnAudioFocusGain = false
        try {
            requestMusicAudioFocus()
            mp.start()
            isStreamPlaying = true
            val pos = mp.currentPosition.toLong()
            updateMediaSessionState(true, pos)
            updateMediaMetadataAndNotification()
            mainHandler.removeCallbacks(positionTicker)
            mainHandler.postDelayed(positionTicker, 1000L)
            onStreamStateChanged?.invoke("playing")
        } catch (_: Throwable) {}
    }

    fun seekStream(seconds: Double) {
        val mp = mediaPlayer ?: return
        if (!isPrepared) return
        try {
            val ms = (seconds.coerceAtLeast(0.0) * 1000.0).toInt()
            mp.seekTo(ms)
            updateMediaSessionState(isStreamPlaying, ms.toLong())
            onPositionUpdate?.invoke(seconds, currentDurationSec)
        } catch (_: Throwable) {}
    }

    fun setStreamVolume(volume: Double) {
        streamVolume = volume.toFloat().coerceIn(0f, 1f)
        if (!isPrepared) return
        try {
            mediaPlayer?.setVolume(streamVolume, streamVolume)
        } catch (_: Throwable) {}
    }

    fun stopStream() {
        streamGeneration.incrementAndGet()
        isPrepared = false
        isStreamPlaying = false
        resumeOnAudioFocusGain = false
        mainHandler.removeCallbacks(positionTicker)
        try { mediaPlayer?.stop() } catch (_: Throwable) {}
        try { mediaPlayer?.release() } catch (_: Throwable) {}
        mediaPlayer = null
        currentArtwork = null
        cancelMediaNotification()
        abandonMusicAudioFocus()
    }
}

package app.tempo.tempo

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DotaroAudioEngine.init(this)

        val audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.dotaro/audio")
        DotaroAudioEngine.onStreamStateChanged = { state ->
            mainHandler.post {
                try { audioChannel.invokeMethod("onStreamState", state) } catch (_: Throwable) {}
            }
        }
        DotaroAudioEngine.onRemoteCommand = { cmd ->
            mainHandler.post {
                try { audioChannel.invokeMethod("onRemoteCommand", cmd) } catch (_: Throwable) {}
            }
        }
        DotaroAudioEngine.onPositionUpdate = { pos, dur ->
            mainHandler.post {
                try {
                    audioChannel.invokeMethod(
                        "onPositionUpdate",
                        mapOf("position" to pos, "duration" to dur)
                    )
                } catch (_: Throwable) {}
            }
        }

        audioChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startAmbient" -> {
                    val mode = call.argument<String>("mode") ?: "rain"
                    val volume = call.argument<Double>("volume") ?: 0.55
                    DotaroAudioEngine.startAmbient(mode, volume)
                    result.success(true)
                }
                "setAmbientVolume" -> {
                    val volume = call.argument<Double>("volume") ?: 0.55
                    DotaroAudioEngine.setAmbientVolume(volume)
                    result.success(true)
                }
                "stopAmbient" -> {
                    DotaroAudioEngine.stopAmbient()
                    result.success(true)
                }
                "playStream" -> {
                    val url = call.argument<String>("url")
                    val title = call.argument<String>("title") ?: "Dotaro Audio"
                    val artist = call.argument<String>("artist") ?: "Dotaro Focus Studio"
                    val artworkUrl = call.argument<String>("artworkUrl")
                    val durationSeconds = call.argument<Double>("durationSeconds") ?: 0.0
                    val hasQueue = call.argument<Boolean>("hasQueue") ?: false
                    val volume = call.argument<Double>("volume") ?: 0.72
                    if (url.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        result.success(
                            DotaroAudioEngine.playStream(
                                url, title, artist, artworkUrl, durationSeconds, hasQueue, volume
                            )
                        )
                    }
                }
                "pauseStream" -> {
                    DotaroAudioEngine.pauseStream()
                    result.success(true)
                }
                "resumeStream" -> {
                    DotaroAudioEngine.resumeStream()
                    result.success(true)
                }
                "seekStream" -> {
                    val seconds = call.argument<Double>("seconds") ?: 0.0
                    DotaroAudioEngine.seekStream(seconds)
                    result.success(true)
                }
                "setStreamVolume" -> {
                    val volume = call.argument<Double>("volume") ?: 0.72
                    DotaroAudioEngine.setStreamVolume(volume)
                    result.success(true)
                }
                "stopStream" -> {
                    DotaroAudioEngine.stopStream()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        DotaroAudioEngine.onStreamStateChanged = null
        DotaroAudioEngine.onRemoteCommand = null
        DotaroAudioEngine.onPositionUpdate = null
        if (isFinishing && !isChangingConfigurations) {
            DotaroAudioEngine.stopAmbient()
            DotaroAudioEngine.stopStream()
        }
        super.onDestroy()
    }
}

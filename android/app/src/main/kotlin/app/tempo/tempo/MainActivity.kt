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
        val audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.dotaro/audio")
        DotaroAudioEngine.onStreamStateChanged = { state ->
            mainHandler.post {
                try {
                    audioChannel.invokeMethod("onStreamState", state)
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
                    val volume = call.argument<Double>("volume") ?: 0.72
                    if (url.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        result.success(DotaroAudioEngine.playStream(url, volume))
                    }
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
        DotaroAudioEngine.stopAmbient()
        DotaroAudioEngine.stopStream()
        super.onDestroy()
    }
}

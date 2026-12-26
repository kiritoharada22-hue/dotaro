package app.tempo.tempo

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.dotaro/audio")
            .setMethodCallHandler { call, result ->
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
        DotaroAudioEngine.stopAmbient()
        DotaroAudioEngine.stopStream()
        super.onDestroy()
    }
}

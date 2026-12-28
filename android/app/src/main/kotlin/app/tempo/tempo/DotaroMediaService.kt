package app.tempo.tempo

import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Lightweight Android Foreground Service (`mediaPlayback`) keeping Dotaro's
 * native music / 24-7 Focus Radio stream alive smoothly while the screen is locked
 * on Android 12–15 without Doze / App Standby throttling.
 */
class DotaroMediaService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notif = DotaroAudioEngine.buildCurrentNotification(this, requirePlaying = true)
        if (notif != null) {
            startForegroundCompat(notif)
        } else {
            // Android 8+ requires startForeground() before stopSelf() when launched
            // via startForegroundService() to avoid ForegroundServiceDidNotStartInTimeException.
            startForegroundCompat(buildMinimalFallbackNotification())
            stopForegroundCompat(removeNotification = true)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun buildMinimalFallbackNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, DotaroAudioEngine.MEDIA_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Dotaro Audio")
            .build()
    }

    private fun startForegroundCompat(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    DotaroAudioEngine.MEDIA_NOTIF_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(DotaroAudioEngine.MEDIA_NOTIF_ID, notification)
            }
        } catch (_: Throwable) {
            // Gracefully fall back to standard notification if OEM blocks FGS
        }
    }

    private fun stopForegroundCompat(removeNotification: Boolean = false) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(
                    if (removeNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH,
                )
            } else {
                @Suppress("DEPRECATION")
                stopForeground(removeNotification)
            }
        } catch (_: Throwable) {}
    }

    override fun onDestroy() {
        stopForegroundCompat(removeNotification = false)
        super.onDestroy()
    }

    companion object {
        fun syncForeground(context: Context) {
            try {
                val intent = Intent(context, DotaroMediaService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {}
        }

        fun stop(context: Context) {
            try {
                // stopService works cleanly from both foreground AND background on Android 8–15!
                context.stopService(Intent(context, DotaroMediaService::class.java))
            } catch (_: Throwable) {}
        }
    }
}

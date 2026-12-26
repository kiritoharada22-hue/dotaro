package app.tempo.tempo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class TempoCountdownWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString("tempo_deadline_title", "No active deadlines") ?: "No active deadlines"
        val countdown = widgetData.getString("tempo_deadline_countdown", "All clear") ?: "All clear"
        val priority = widgetData.getString("tempo_deadline_priority", "Calm") ?: "Calm"
        val progress = widgetData.getInt("tempo_deadline_progress", 0)
        val dueEpochMs = try {
            widgetData.getLong("tempo_deadline_due_epoch_ms", 0L)
        } catch (_: ClassCastException) {
            widgetData.getInt("tempo_deadline_due_epoch_ms", 0).toLong()
        }

        val nowMs = System.currentTimeMillis()
        val remainingMs = dueEpochMs - nowMs
        // Use native live Android Chronometer countdown for upcoming deadlines within 24h!
        val useLiveChrono = Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            remainingMs in 60_000L..86_400_000L

        val launchIntent = Intent(context, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            context,
            102,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tempo_countdown_widget)
            views.setTextViewText(R.id.tv_cd_badge, "DEADLINE · ${priority.uppercase()}")
            if (useLiveChrono) {
                views.setViewVisibility(R.id.tv_cd_time, View.GONE)
                views.setViewVisibility(R.id.ch_cd_live, View.VISIBLE)
                views.setChronometerCountDown(R.id.ch_cd_live, true)
                views.setChronometer(
                    R.id.ch_cd_live,
                    SystemClock.elapsedRealtime() + remainingMs,
                    "%s left",
                    true,
                )
            } else {
                views.setViewVisibility(R.id.ch_cd_live, View.GONE)
                views.setViewVisibility(R.id.tv_cd_time, View.VISIBLE)
                views.setTextViewText(R.id.tv_cd_time, countdown)
            }
            views.setTextViewText(R.id.tv_cd_title, title)
            views.setProgressBar(R.id.pb_cd_progress, 100, progress, false)
            views.setOnClickPendingIntent(R.id.tempo_countdown_root, pendingIntent)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

package app.tempo.tempo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

class TempoTodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val dateLabel = widgetData.getString("tempo_date", "Today") ?: "Today"
        val summary = widgetData.getString("tempo_summary", "0 of 0 done") ?: "0 of 0 done"
        val nextTitle = widgetData.getString("tempo_next_title", "Open Dotaro to plan") ?: "Open Dotaro to plan"
        val nextSub = widgetData.getString("tempo_next_sub", "") ?: ""
        val rawItems = widgetData.getString("tempo_today_items", "[]") ?: "[]"

        val lines = mutableListOf<String>()
        try {
            val arr = JSONArray(rawItems)
            for (i in 0 until minOf(arr.length(), 4)) {
                val obj = arr.getJSONObject(i)
                val check = if (obj.optBoolean("done", false)) "✓" else "•"
                val title = obj.optString("title", "")
                val sub = obj.optString("subtitle", "")
                lines.add("$check $title  ($sub)")
            }
        } catch (_: Exception) {
        }
        val listText = if (lines.isEmpty()) "Nothing today. Tap to add." else lines.joinToString("\n")

        val launchIntent = Intent(context, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            context,
            101,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tempo_today_widget)
            views.setTextViewText(R.id.tv_today_header, "DOTARO • $dateLabel")
            views.setTextViewText(R.id.tv_today_summary, summary)
            views.setTextViewText(R.id.tv_today_next, "$nextTitle  $nextSub".trim())
            views.setTextViewText(R.id.tv_today_list, listText)
            views.setOnClickPendingIntent(R.id.tempo_today_root, pendingIntent)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

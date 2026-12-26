package app.tempo.tempo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

class TempoChecklistWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val raw = widgetData.getString("tempo_checklist_items", "[]") ?: "[]"
        val rowIds = intArrayOf(
            R.id.tv_cl_row_0,
            R.id.tv_cl_row_1,
            R.id.tv_cl_row_2,
            R.id.tv_cl_row_3,
        )

        val entries = mutableListOf<Triple<String, String, Boolean>>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until minOf(arr.length(), rowIds.size)) {
                val obj = arr.getJSONObject(i)
                val id = obj.optString("id", "")
                val title = obj.optString("title", "")
                val sub = obj.optString("subtitle", "")
                val done = obj.optBoolean("done", false)
                entries.add(Triple(id, "$title · $sub", done))
            }
        } catch (_: Exception) {
        }

        val launchIntent = Intent(context, MainActivity::class.java)
        val openPendingIntent = PendingIntent.getActivity(
            context,
            103,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tempo_checklist_widget)
            views.setTextViewText(R.id.tv_cl_header, "DOTARO · DAILY ROUTINES")
            views.setOnClickPendingIntent(R.id.tv_cl_header, openPendingIntent)
            views.setOnClickPendingIntent(R.id.tempo_checklist_root, openPendingIntent)

            if (entries.isEmpty()) {
                views.setViewVisibility(R.id.tv_cl_empty, View.VISIBLE)
                for (rid in rowIds) {
                    views.setViewVisibility(rid, View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.tv_cl_empty, View.GONE)
                for (i in rowIds.indices) {
                    val rid = rowIds[i]
                    if (i < entries.size) {
                        val (itemId, label, done) = entries[i]
                        val box = if (done) "☑" else "☐"
                        views.setViewVisibility(rid, View.VISIBLE)
                        views.setTextViewText(rid, "$box  $label")
                        if (itemId.isNotEmpty()) {
                            // Tap routine directly on Home Screen to toggle done without opening app!
                            val toggleIntent = HomeWidgetBackgroundIntent.getBroadcast(
                                context,
                                Uri.parse("tempo://toggle_routine?id=${Uri.encode(itemId)}"),
                            )
                            views.setOnClickPendingIntent(rid, toggleIntent)
                        }
                    } else {
                        views.setViewVisibility(rid, View.GONE)
                    }
                }
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

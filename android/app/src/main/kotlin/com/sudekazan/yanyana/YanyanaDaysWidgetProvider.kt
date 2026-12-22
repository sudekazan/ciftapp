package com.sudekazan.yanyana

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar
import java.util.concurrent.TimeUnit

/**
 * Android home screen widget: "N days together" and the reunion countdown.
 * Reads what `WidgetSyncService` (Dart) saves with home_widget; the texts
 * come already translated from the app (`widget_*` keys), so nothing here
 * depends on the phone language. Mirrors the iOS `YanyanaDaysWidget`.
 */
class YanyanaDaysWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildViews(context, widgetData, isWide(appWidgetManager, id)))
        }
    }

    // Resized: the place is shown only when there is room for it.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val data = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, data, isWide(appWidgetManager, appWidgetId)))
    }

    private fun isWide(manager: AppWidgetManager, id: Int): Boolean =
        manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) >= WIDE_MIN_DP

    private fun buildViews(context: Context, data: SharedPreferences, wide: Boolean): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.yanyana_days_widget)
        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )

        val days = daysSince(data.getString("relationship_start_day", null))
        if (days != null) {
            views.setTextViewText(R.id.widget_days, days.toString())
            // Singular for 1 ("1 day together"); older app versions only saved the plural.
            val label = (if (days == 1L) data.getString("widget_day_together", null) else null)
                ?: data.getString("widget_days_together", null)
            views.setTextViewText(R.id.widget_label, label ?: "")
            views.setViewVisibility(R.id.widget_days, View.VISIBLE)
            views.setViewVisibility(R.id.widget_label, View.VISIBLE)
        } else {
            views.setTextViewText(R.id.widget_days, "Yanyana")
            views.setViewVisibility(R.id.widget_label, View.GONE)
        }

        val left = reunionDaysLeft(data)
        if (left != null) {
            val text = when (left) {
                0L -> data.getString("widget_reunion_today", null)
                1L -> data.getString("widget_reunion_day", null)
                    ?: data.getString("widget_reunion_days", null)?.replace("{n}", "1")
                else -> data.getString("widget_reunion_days", null)?.replace("{n}", left.toString())
            }
            views.setTextViewText(R.id.widget_reunion, text ?: "")
            views.setViewVisibility(R.id.widget_reunion, if (text.isNullOrEmpty()) View.GONE else View.VISIBLE)
            val place = data.getString("reunion_location", null)
            views.setTextViewText(R.id.widget_place, place ?: "")
            views.setViewVisibility(R.id.widget_place, if (wide && !place.isNullOrEmpty()) View.VISIBLE else View.GONE)
        } else {
            views.setViewVisibility(R.id.widget_reunion, View.GONE)
            views.setViewVisibility(R.id.widget_place, View.GONE)
        }
        return views
    }

    companion object {
        private const val WIDE_MIN_DP = 200

        private fun startOfDay(cal: Calendar): Calendar = cal.apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        /** Whole calendar days between two midnights (DST safe: rounded). */
        private fun daysBetween(from: Calendar, to: Calendar): Long =
            Math.round((to.timeInMillis - from.timeInMillis) / TimeUnit.DAYS.toMillis(1).toDouble())

        /** "2024-01-31" → days until today, or null. */
        fun daysSince(day: String?): Long? {
            val m = Regex("""^(\d{4})-(\d{2})-(\d{2})""").find(day ?: return null) ?: return null
            val (y, mo, d) = m.destructured
            val start = startOfDay(Calendar.getInstance().apply { set(y.toInt(), mo.toInt() - 1, d.toInt()) })
            val days = daysBetween(start, startOfDay(Calendar.getInstance()))
            return if (days >= 0) days else null
        }

        /** Days to the reunion (0 = today), or null when none is coming. */
        private fun reunionDaysLeft(data: SharedPreferences): Long? {
            // home_widget stores Dart ints as Int or Long depending on size.
            val ms = (data.all["reunion_at_ms"] as? Number)?.toLong() ?: return null
            val reunion = startOfDay(Calendar.getInstance().apply { timeInMillis = ms })
            val left = daysBetween(startOfDay(Calendar.getInstance()), reunion)
            return if (left >= 0) left else null
        }
    }
}

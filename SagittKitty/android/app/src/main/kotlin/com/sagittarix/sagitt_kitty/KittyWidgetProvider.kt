package com.sagittarix.sagitt_kitty

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen widget: current task, level and today's counters. */
class KittyWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.kitty_widget).apply {
                setTextViewText(R.id.widget_title, widgetData.getString("title", "sagitt.kitty"))
                setTextViewText(
                    R.id.widget_task,
                    widgetData.getString("task", "Open sagitt.kitty to get your next task."),
                )
                setTextViewText(R.id.widget_stats, widgetData.getString("stats", ""))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

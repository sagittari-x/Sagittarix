package com.example.boy_trainer

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen widget: current task, level and today's counters. */
class GoodBoyWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.good_boy_widget).apply {
                setTextViewText(R.id.widget_title, widgetData.getString("title", "sagitt.puppy"))
                setTextViewText(
                    R.id.widget_task,
                    widgetData.getString("task", "Open sagitt.puppy to get your next task."),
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

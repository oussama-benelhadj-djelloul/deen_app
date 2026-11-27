package com.example.deen_app.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle
import android.text.Layout
import android.view.View
import android.widget.RemoteViews
import com.example.deen_app.widgets.TextImage.Weight
import com.example.deen_app.MainActivity
import com.example.deen_app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

// Small: next prayer
class NextPrayerWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = Widgets.update(context, appWidgetManager, appWidgetIds, Widgets::nextPrayer)
}

// Medium: today's prayers
class TodayPrayersWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = Widgets.update(context, appWidgetManager, appWidgetIds, Widgets::todayPrayers)
}

// Medium: dhikr
class DhikrWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = Widgets.update(context, appWidgetManager, appWidgetIds, Widgets::dhikr)
}

// Fires every minute while widgets exist, so the countdown stays current
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Widgets.updateAll(context)
}

object Widgets {
    private val providers = listOf(
        NextPrayerWidget::class.java,
        TodayPrayersWidget::class.java,
        DhikrWidget::class.java,
    )

    fun update(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
        render: (Context, WidgetData?, Long, Float) -> RemoteViews,
    ) {
        val data = WidgetData.load(context)
        val now = System.currentTimeMillis()
        for (id in ids) {
            manager.updateAppWidget(id, render(context, data, now, widthDp(manager, id)))
        }
        scheduleTick(context)
    }

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (provider in providers) {
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            if (ids.isEmpty()) continue
            val intent = Intent(context, provider).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            context.sendBroadcast(intent)
        }
    }

    // Next update at the start of the coming minute. Inexact and
    // non-waking: it only runs while the phone is awake.
    private fun scheduleTick(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val any = providers.any {
            manager.getAppWidgetIds(ComponentName(context, it)).isNotEmpty()
        }
        val pending = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetTickReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val alarms = context.getSystemService(AlarmManager::class.java)
        if (!any) {
            alarms.cancel(pending)
            return
        }
        val nextMinute = (System.currentTimeMillis() / 60000 + 1) * 60000
        alarms.set(AlarmManager.RTC, nextMinute, pending)
    }

    // Current width of a widget on the home screen (portrait), in dp
    private fun widthDp(manager: AppWidgetManager, id: Int): Float {
        val options: Bundle = manager.getAppWidgetOptions(id)
        return options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0).toFloat()
    }

    private fun RemoteViews.text(
        context: Context,
        id: Int,
        text: String,
        sizeSp: Float,
        weight: Weight,
        color: Int,
        maxWidthDp: Float,
        maxLines: Int = 1,
        lineHeight: Float = 1.5f,
    ) {
        if (text.isEmpty()) {
            setViewVisibility(id, View.GONE)
            return
        }
        setViewVisibility(id, View.VISIBLE)
        setImageViewBitmap(
            id,
            TextImage.draw(context, text, sizeSp, weight, color, maxWidthDp, maxLines, lineHeight),
        )
        setContentDescription(id, text)
    }

    // Each widget has a light and a dark copy of its content (ids with a
    // "_dark" suffix); the phone's dark mode decides which one shows.
    private class Layer(val context: Context, val dark: Boolean) {
        val c = WidgetColors(dark)
        fun id(name: String): Int = context.resources.getIdentifier(
            if (dark) "${name}_dark" else name, "id", context.packageName,
        )
    }

    private fun base(context: Context, layout: Int): RemoteViews =
        RemoteViews(context.packageName, layout).apply {
            // Tap opens the app
            setOnClickPendingIntent(
                R.id.root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
            )
        }

    private fun layers(context: Context) = listOf(Layer(context, false), Layer(context, true))

    fun nextPrayer(context: Context, data: WidgetData?, now: Long, widthDp: Float): RemoteViews {
        val views = base(context, R.layout.widget_next_prayer)
        val w = (if (widthDp > 0) widthDp else 150f) - 32f // minus padding
        val next = data?.nextPrayer(now)

        for (l in layers(context)) {
            val c = l.c
            views.text(context, l.id("label"), "الصلاة القادمة", 13f, Weight.Medium, c.zinc400, w)
            if (next == null) {
                views.text(context, l.id("name"), "", 28f, Weight.Bold, c.zinc700, w)
                views.text(context, l.id("time"), "", 18f, Weight.SemiBold, c.zinc600, w)
                views.text(
                    context, l.id("countdown"), context.getString(R.string.widget_empty),
                    13f, Weight.Medium, c.zinc500, w, maxLines = 2,
                )
                continue
            }
            views.text(context, l.id("name"), next.name, 28f, Weight.Bold, c.zinc700, w, lineHeight = 1.25f)
            views.text(context, l.id("time"), WidgetData.formatTime(next.time), 18f, Weight.SemiBold, c.zinc600, w, lineHeight = 1.3f)
            views.text(context, l.id("countdown"), WidgetData.countdown(next.time, now), 13f, Weight.Medium, c.zinc500, w)
        }
        return views
    }

    fun todayPrayers(context: Context, data: WidgetData?, now: Long, widthDp: Float): RemoteViews {
        val views = base(context, R.layout.widget_today_prayers)
        val w = (if (widthDp > 0) widthDp else 320f) - 28f
        val cellW = (w - 8f) / 3
        val today = data?.todayPrayers(now) ?: emptyList()
        val next = data?.nextPrayer(now)

        for (l in layers(context)) {
            val c = l.c
            views.text(context, l.id("title"), "مواقيت الصلاة", 16f, Weight.Bold, c.zinc600, w / 2)
            views.text(
                context, l.id("location"), data?.location ?: context.getString(R.string.widget_empty),
                12f, Weight.Regular, c.zinc400, w / 2 - 12f,
            )
            for (i in 0 until 6) {
                val p = today.getOrNull(i)
                val isNext = p != null && next != null && p.time == next.time
                views.text(context, l.id("name$i"), p?.name ?: "", 13f, Weight.Regular, if (isNext) c.zinc600 else c.zinc400, cellW)
                views.text(
                    context, l.id("time$i"), p?.let { WidgetData.formatTime(it.time) } ?: "",
                    16f, Weight.SemiBold, if (isNext) c.foreground else c.zinc600, cellW, lineHeight = 1.3f,
                )
                views.setInt(
                    l.id("cell$i"),
                    "setBackgroundResource",
                    when {
                        !isNext -> 0
                        l.dark -> R.drawable.widget_pill_dark
                        else -> R.drawable.widget_pill_light
                    },
                )
            }
        }
        return views
    }

    fun dhikr(context: Context, data: WidgetData?, now: Long, widthDp: Float): RemoteViews {
        val views = base(context, R.layout.widget_dhikr)
        val w = (if (widthDp > 0) widthDp else 320f) - 32f
        val dhikr = data?.currentDhikr(now)

        for (l in layers(context)) {
            val c = l.c
            views.text(context, l.id("label"), dhikr?.first ?: "", 13f, Weight.Medium, c.zinc400, w)
            views.text(
                context, l.id("text"), dhikr?.second ?: context.getString(R.string.widget_empty),
                16f, Weight.Medium, c.zinc700, w, maxLines = 4, lineHeight = 1.6f,
            )
        }
        return views
    }
}

package com.sagittarix.core

import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import java.util.Date
import kotlin.math.roundToInt
import kotlin.random.Random
import org.json.JSONArray
import org.json.JSONObject

// Home screen widgets of sagitt.puppy and sagitt.kitty; each app lists them in
// its own manifest. The state comes from home_widgets.dart. A widget never
// writes the app's data: a tap and a chosen phrase wait for the app to take them.

private const val STATE = "sagittarix_state"
private const val TAP = "sagittarix_tap"
private const val PHRASE = "sagittarix_phrase"

private const val ACTION_BUTTON = "com.sagittarix.widget.BUTTON"
private const val ACTION_REDRAW = "com.sagittarix.widget.REDRAW"
private const val MINUTE = 60_000L
private const val HOUR = 60 * MINUTE

/** The storage of the home_widget plugin, which the apps write the state to. */
private fun widgetPrefs(context: Context): SharedPreferences =
    context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)

private fun uri(what: String): Uri = Uri.parse("sagittwidget://tap/$what")

private fun JSONArray?.objects(): List<JSONObject> =
    if (this == null) emptyList() else (0 until length()).map(::getJSONObject)

internal object WidgetLogic {
    /** Calendar days from [a] to [b]; rounded, so a summer time change costs none. */
    fun days(a: Long, b: Long): Int = ((midnight(b) - midnight(a)) / (24.0 * HOUR)).roundToInt()

    /** Start of the day of [at], or of the day [plus] days later. */
    fun midnight(at: Long, plus: Int = 0): Long = Calendar.getInstance().run {
        timeInMillis = at
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
        add(Calendar.DAY_OF_MONTH, plus)
        timeInMillis
    }

    /** Another item than [current], at random by weight; null when there is none. */
    fun other(weights: Map<String, Double>, current: String?, random: Random = Random): String? {
        val pool = weights.filter { it.key != current }
        var roll = random.nextDouble() * pool.values.sum()
        for ((id, weight) in pool) {
            roll -= weight
            if (roll < 0) return id
        }
        return pool.keys.lastOrNull()
    }

    /** The same odds as SagittWidgets: a yes in 10%, otherwise mostly a no. */
    fun answer(random: Random = Random): String = when {
        random.nextInt(100) < 10 -> "yes"
        else -> when (random.nextInt(9)) {
            in 0..5 -> "no"
            in 6..7 -> "edge"
            else -> "ruin"
        }
    }
}

/** What one drawing of a widget needs. */
class WidgetScene(val context: Context, private val widget: Class<*>, val views: RemoteViews) {
    val prefs = widgetPrefs(context)
    val now = System.currentTimeMillis()
    val state = JSONObject(prefs.getString(STATE, null) ?: "{}")

    /** Neutral mode or a PIN: numbers only. Also until the app was opened once. */
    val private = state.optBoolean("private", true)
    val accent = state.optLong("accent", 0xFFAE8DF9).toInt()

    /** The app's current day, and when the next one starts. */
    private val days = state.optJSONArray("days").objects()
    val today = days.lastOrNull { it.getLong("from") <= now }
    val nextDay = days.firstOrNull { it.getLong("from") > now }?.getLong("from")

    fun text(id: Int, value: CharSequence?) {
        views.setTextViewText(id, value ?: "")
        views.setViewVisibility(id, if (value == null) View.GONE else View.VISIBLE)
    }

    fun label(value: String) = text(R.id.sagitt_label, value.uppercase())

    /** Opens the app at [what]: a section, or `stop`. */
    fun opens(what: String, id: Int = android.R.id.background) = views.setOnClickPendingIntent(
        id,
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, WidgetTapActivity::class.java).setData(uri(what))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        ),
    )

    /** A button the widget answers by itself; hidden without a [text]. */
    fun button(id: Int, text: CharSequence?, what: String = "") {
        text(id, text)
        views.setTextColor(id, accent)
        if (text != null) views.setOnClickPendingIntent(id, broadcast(ACTION_BUTTON, uri(what)))
    }

    fun broadcast(action: String, data: Uri? = null): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, widget).setAction(action).setData(data),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun time(at: Long): String = DateFormat.getTimeFormat(context).format(Date(at))
}

abstract class SagittWidget(private val layout: Int) : AppWidgetProvider() {
    /** Fills the widget; returns when it has to be drawn again without the app. */
    protected abstract fun draw(s: WidgetScene): Long?

    protected open fun pressed(button: String, context: Context, prefs: SharedPreferences) {}

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_BUTTON ->
                pressed(intent.data?.lastPathSegment ?: "", context, widgetPrefs(context))
            ACTION_REDRAW -> {}
            else -> return super.onReceive(context, intent)
        }
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
        if (ids.isNotEmpty()) onUpdate(context, manager, ids)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val scene = WidgetScene(context, javaClass, RemoteViews(context.packageName, layout))
        val next = draw(scene)
        manager.updateAppWidget(ids, scene.views)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val redraw = scene.broadcast(ACTION_REDRAW)
        // Does not wake the phone. Without the exact alarm permission Android
        // allows no window under 10 minutes; a timer counts below zero until then.
        if (next != null) {
            alarms.setWindow(AlarmManager.RTC, next, 10 * MINUTE, redraw)
        } else {
            alarms.cancel(redraw)
        }
    }
}

/** Notes what was tapped and when, then opens the app, which reads and clears it. */
class WidgetTapActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        intent.data?.lastPathSegment?.let {
            val tap = "$it|${System.currentTimeMillis()}"
            widgetPrefs(this).edit().putString(TAP, tap).commit()
        }
        packageManager.getLaunchIntentForPackage(packageName)?.let(::startActivity)
        finish()
    }
}

/** The phrase of the moment, with a reroll. */
class PhraseWidget : SagittWidget(R.layout.sagitt_widget_phrase) {
    override fun draw(s: WidgetScene): Long? {
        val phrases = s.state.optJSONArray("phrases").objects()
        val picked = s.prefs.getString(PHRASE, null)
        val phrase = phrases.find { it.getString("id") == picked } ?: s.state.optJSONObject("phrase")
        s.label("Phrase")
        s.text(
            R.id.sagitt_line,
            if (s.private) "Tap to open." else phrase?.getString("text") ?: "No phrase yet",
        )
        s.button(R.id.sagitt_button, if (phrases.size > 1) "Another" else null, "another")
        s.opens("home")
        return null
    }

    override fun pressed(button: String, context: Context, prefs: SharedPreferences) {
        val state = JSONObject(prefs.getString(STATE, null) ?: return)
        val weights = state.optJSONArray("phrases").objects()
            .associate { it.getString("id") to it.optDouble("weight", 1.0) }
        val current = prefs.getString(PHRASE, null)?.takeIf(weights::containsKey)
            ?: state.optJSONObject("phrase")?.getString("id")
        WidgetLogic.other(weights, current)?.let { prefs.edit().putString(PHRASE, it).apply() }
    }
}

/** Level, XP and streak. */
class LevelWidget : SagittWidget(R.layout.sagitt_widget_level) {
    override fun draw(s: WidgetScene): Long? {
        val level = s.state.optInt("level")
        val xp = s.state.optInt("xp")
        val goal = s.state.optInt("xp_for_next")
        val share = if (goal > 0) (1000L * xp / goal).toInt().coerceIn(0, 1000) else 0
        val streak = s.today?.getInt("streak") ?: 0
        s.label("Level")
        s.text(R.id.sagitt_big, if (level > 0) "Lv $level" else "–")
        s.views.setTextColor(R.id.sagitt_big, s.accent)
        s.bar(share)
        s.text(R.id.sagitt_line, if (s.private) "${share / 10}%" else "$xp / $goal XP")
        s.text(R.id.sagitt_side, if (s.private) "$streak d" else "$streak-day streak")
        s.opens("progress")
        return s.nextDay
    }
}

private fun WidgetScene.bar(share: Int) {
    views.setProgressBar(R.id.sagitt_bar, 1000, share, false)
    if (Build.VERSION.SDK_INT >= 31) {
        views.setColorStateList(R.id.sagitt_bar, "setProgressTintList", ColorStateList.valueOf(accent))
    }
}

/** What is done today and what still waits. */
class TodayWidget : SagittWidget(R.layout.sagitt_widget_today) {
    override fun draw(s: WidgetScene): Long? {
        val done = s.today?.getInt("done") ?: 0
        val goal = s.state.optInt("goal")
        s.label("Today")
        s.text(R.id.sagitt_side, "$done / $goal")
        s.bar(if (goal > 0) (1000 * done / goal).coerceAtMost(1000) else 0)
        // What was done yesterday goes away with the day, also without the app.
        val sameDay = s.today === s.state.optJSONArray("days")?.optJSONObject(0) && s.today != null
        val rows = s.state.optJSONArray("rows").objects()
            .filter { sameDay || !it.getBoolean("done") }
        s.text(
            R.id.sagitt_line,
            if (s.private) "Tap to open." else if (rows.isEmpty()) "Nothing planned" else null,
        )
        s.views.removeAllViews(R.id.sagitt_rows)
        for (row in rows.take(MAX_ROWS)) {
            val isDone = row.getBoolean("done")
            val view = RemoteViews(s.context.packageName, R.layout.sagitt_widget_row)
            view.setTextViewText(R.id.sagitt_row_mark, if (isDone) "✓" else "○")
            view.setTextColor(R.id.sagitt_row_mark, s.accent)
            view.setTextViewText(R.id.sagitt_row_text, row.getString("text"))
            if (isDone) {
                view.setInt(
                    R.id.sagitt_row_text,
                    "setPaintFlags",
                    Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG,
                )
                view.setTextColor(R.id.sagitt_row_text, s.context.getColor(R.color.sagitt_widget_muted))
            }
            s.views.addView(R.id.sagitt_rows, view)
        }
        s.opens("tasks")
        return s.nextDay
    }

    private companion object {
        const val MAX_ROWS = 8
    }
}

/** Time left in the session or task; the system counts the seconds. */
class TimerWidget : SagittWidget(R.layout.sagitt_widget_timer) {
    override fun draw(s: WidgetScene): Long? {
        val timer = s.state.optJSONObject("timer")
        val start = timer?.getLong("start") ?: 0
        val end = timer?.takeIf { !it.isNull("end") }?.getLong("end")
        val still = when {
            timer == null -> "No timer"
            timer.getBoolean("hidden") -> "Time hidden"
            end != null && end <= s.now -> "Time is up"
            else -> null
        }
        s.label(timer?.getString("label") ?: "Timer")
        s.text(R.id.sagitt_line, still)
        s.views.setViewVisibility(R.id.sagitt_clock, if (still == null) View.VISIBLE else View.GONE)
        s.views.setTextColor(R.id.sagitt_clock, s.accent)
        s.views.setChronometerCountDown(R.id.sagitt_clock, end != null)
        s.views.setChronometer(
            R.id.sagitt_clock,
            SystemClock.elapsedRealtime() + (end ?: start) - s.now,
            null,
            still == null,
        )
        s.opens(if (timer == null) "home" else "timer")
        return end?.takeIf { still == null }
    }
}

/** The safeword. The same in every mode. */
class StopWidget : SagittWidget(R.layout.sagitt_widget_stop) {
    override fun draw(s: WidgetScene): Long? {
        s.opens("stop")
        return null
    }
}

/** Days since the last orgasm, and the record. Kept by the widget itself. */
class DenialWidget : SagittWidget(R.layout.sagitt_widget_denial) {
    override fun draw(s: WidgetScene): Long? {
        val since = s.prefs.getLong(SINCE, 0)
        val days = WidgetLogic.days(since, s.now).coerceAtLeast(0)
        val asked = s.prefs.getLong(ASKED, 0) + MINUTE
        val counting = since != 0L
        val asking = counting && !s.private && asked > s.now
        val lines = s.context.resources.getStringArray(R.array.sagitt_widget_denial)
        val words = counting && !s.private && !asking
        s.label(if (s.private) "Days" else "Denial")
        s.text(R.id.sagitt_big, if (counting && !asking) "$days" else null)
        s.views.setTextColor(R.id.sagitt_big, s.accent)
        s.text(R.id.sagitt_side, if (words) "Record ${maxOf(days, s.prefs.getInt(RECORD, 0))}" else null)
        s.text(
            R.id.sagitt_line,
            when {
                !counting -> "Not counting yet"
                asking -> "No lying to me."
                words -> lines[FROM.indexOfLast { days >= it }]
                else -> null
            },
        )
        when {
            !counting -> s.button(R.id.sagitt_button, "Start", "reset")
            asking -> s.button(R.id.sagitt_button, "Yes, reset", "reset")
            words -> s.button(R.id.sagitt_button, "I came", "ask")
            else -> s.button(R.id.sagitt_button, null)
        }
        s.button(R.id.sagitt_button2, if (asking) "Keep it" else null, "keep")
        return if (asking) asked else if (counting) WidgetLogic.midnight(s.now, 1) else null
    }

    override fun pressed(button: String, context: Context, prefs: SharedPreferences) {
        val now = System.currentTimeMillis()
        val edit = prefs.edit().remove(ASKED)
        when (button) {
            "ask" -> edit.putLong(ASKED, now)
            "reset" -> {
                val since = prefs.getLong(SINCE, 0)
                val days = if (since == 0L) 0 else WidgetLogic.days(since, now)
                edit.putInt(RECORD, maxOf(days, prefs.getInt(RECORD, 0))).putLong(SINCE, now)
            }
        }
        edit.apply()
    }

    private companion object {
        const val SINCE = "sagittarix_denial_since"
        const val RECORD = "sagittarix_denial_record"
        const val ASKED = "sagittarix_denial_asked"

        /** From how many days on each line of the string array is said. */
        val FROM = intArrayOf(0, 1, 3, 7, 14, 30)
    }
}

/** May I? The answer is final; a no holds for four hours. */
class PermissionWidget : SagittWidget(R.layout.sagitt_widget_permission) {
    override fun draw(s: WidgetScene): Long? {
        val until = s.prefs.getLong(UNTIL, 0)
        val answer = s.prefs.getString(ANSWER, null)?.takeIf { until == 0L || until > s.now }
        s.label(if (s.private) "Answer" else "Permission")
        val (words, lines, neutral) = when (answer) {
            "yes" -> Triple("YES", R.array.sagitt_widget_yes, "Yes")
            "no" -> Triple("NO", R.array.sagitt_widget_no, "No")
            "edge" -> Triple("EDGE", R.array.sagitt_widget_edge, "Not yet")
            "ruin" -> Triple("RUIN IT", R.array.sagitt_widget_ruin, "Half")
            else -> Triple(null, 0, null)
        }
        s.text(R.id.sagitt_big, if (s.private) neutral else words)
        s.views.setTextColor(
            R.id.sagitt_big,
            if (answer == "no") s.context.getColor(R.color.sagitt_widget_stop) else s.accent,
        )
        s.text(
            R.id.sagitt_line,
            when {
                answer == null -> if (s.private) "Ready" else "Ask. Nicely."
                s.private -> null
                else -> s.context.resources.getStringArray(lines).let {
                    it[s.prefs.getInt(LINE, 0) % it.size]
                }
            },
        )
        s.text(R.id.sagitt_side, if (answer != null && until != 0L) "Ask again at ${s.time(until)}" else null)
        when {
            answer == null -> s.button(R.id.sagitt_button, if (s.private) "Ask" else "May I cum?", "ask")
            until == 0L -> s.button(R.id.sagitt_button, "Done", "done")
            else -> s.button(R.id.sagitt_button, null)
        }
        return until.takeIf { answer != null && it != 0L }
    }

    override fun pressed(button: String, context: Context, prefs: SharedPreferences) {
        val edit = prefs.edit().remove(ANSWER).remove(UNTIL)
        if (button == "ask") {
            val answer = WidgetLogic.answer()
            edit.putString(ANSWER, answer).putInt(LINE, Random.nextInt(1000))
            if (answer == "no") edit.putLong(UNTIL, System.currentTimeMillis() + 4 * HOUR)
        }
        edit.apply()
    }

    private companion object {
        const val ANSWER = "sagittarix_permission_answer"
        const val LINE = "sagittarix_permission_line"
        const val UNTIL = "sagittarix_permission_until"
    }
}

package com.azm.fit

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/**
 * WID1 (D-055 C46, TECHNICAL-1.8.2.md C46): the four home-screen widgets, the reference's streak and weekly
 * goal, each in a 2×2 and a wide size. Android only; iOS is out of scope.
 *
 * Each draws [HomeWidgetStore]'s snapshot, aged to today by [HomeWidgetDisplay.resolve]; with no snapshot
 * (a fresh install, or after sign-out) it asks the user to open AZM. A tap opens the app: the streak widgets
 * on the streak screen, the goal widgets on Home ([HomeWidgetChannel.EXTRA_TARGET]). A non-waking alarm at the
 * next local midnight redraws them so the day marks and the streak move on without the app.
 */
abstract class HomeWidgetProvider : AppWidgetProvider() {
    protected abstract val layout: Int
    protected abstract val target: String

    protected abstract fun bind(context: Context, views: RemoteViews, display: HomeWidgetDisplay)

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = render(context)
        for (id in ids) manager.updateAppWidget(id, views)
        scheduleMidnightRefresh(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_REFRESH) {
            updateAll(context)
            return
        }
        super.onReceive(context, intent)
    }

    private fun render(context: Context): RemoteViews {
        val snapshot = HomeWidgetStore.read(context)
        val display = snapshot?.let { HomeWidgetDisplay.resolve(it, LocalDate.now(ZoneId.systemDefault())) }
        val localized = localizedContext(context, display?.language)
        val views = RemoteViews(context.packageName, layout)
        views.setInt(
            R.id.home_widget_root,
            "setLayoutDirection",
            when {
                display != null -> if (display.rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
                else -> View.LAYOUT_DIRECTION_LOCALE
            },
        )
        views.setOnClickPendingIntent(R.id.home_widget_root, launchIntent(context, target))
        if (display == null) {
            views.setViewVisibility(R.id.home_widget_content, View.GONE)
            views.setViewVisibility(R.id.home_widget_empty, View.VISIBLE)
            val empty = localized.getString(R.string.wid1_empty)
            views.setTextViewText(R.id.home_widget_empty, empty)
            views.setContentDescription(R.id.home_widget_root, empty)
        } else {
            views.setViewVisibility(R.id.home_widget_content, View.VISIBLE)
            views.setViewVisibility(R.id.home_widget_empty, View.GONE)
            bind(localized, views, display)
        }
        return views
    }

    companion object {
        const val ACTION_REFRESH = "com.azm.fit.widget.REFRESH"

        private val PROVIDERS = listOf(
            StreakWidgetSmall::class.java,
            StreakWidget::class.java,
            WeeklyGoalWidgetSmall::class.java,
            WeeklyGoalWidget::class.java,
        )

        /** Redraws every placed AZM widget (after the app writes or clears the snapshot, and at midnight). */
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (provider in PROVIDERS) {
                val ids = manager.getAppWidgetIds(ComponentName(context, provider))
                if (ids.isEmpty()) continue
                context.sendBroadcast(
                    Intent(context, provider)
                        .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
                )
            }
        }

        /** Strings in the app's language (the snapshot's), else the phone's. */
        internal fun localizedContext(context: Context, language: String?): Context {
            if (language == null) return context
            val configuration = Configuration(context.resources.configuration)
            configuration.setLocale(Locale.forLanguageTag(language))
            return context.createConfigurationContext(configuration)
        }

        private fun launchIntent(context: Context, target: String): PendingIntent {
            // Not the launcher's MAIN intent: Android would only bring a running task forward and drop the
            // extra. An action of AZM's own reaches `onNewIntent` (`singleTop`) when the app is open.
            val intent = Intent(context, MainActivity::class.java)
                .setAction(HomeWidgetChannel.ACTION_OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(HomeWidgetChannel.EXTRA_TARGET, target)
            return PendingIntent.getActivity(
                context,
                if (target == HomeWidgetChannel.TARGET_STREAK) 1 else 2,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        /** Inexact and non-waking (RTC): no alarm permission; it fires when the phone next wakes after midnight. */
        private fun scheduleMidnightRefresh(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val zone = ZoneId.systemDefault()
            val midnight = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
            val refresh = PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, StreakWidget::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarms.set(AlarmManager.RTC, midnight + 1_000L, refresh)
        }

        internal fun bindDays(
            context: Context,
            views: RemoteViews,
            display: HomeWidgetDisplay,
            dayLayout: Int,
            withLabels: Boolean,
        ) {
            views.removeAllViews(R.id.home_widget_days)
            val names = context.resources.getStringArray(R.array.wid1_weekday_short)
            for (day in display.days) {
                val cell = RemoteViews(context.packageName, dayLayout)
                val background = when (day.state) {
                    HomeWidgetDayState.DONE -> R.drawable.wid1_day_done
                    HomeWidgetDayState.TODAY -> R.drawable.wid1_day_today
                    else -> R.drawable.wid1_day_plain
                }
                cell.setInt(R.id.home_widget_day_circle, "setBackgroundResource", background)
                if (!withLabels) {
                    // The 2×2 goal's dots: the state alone, no number.
                    views.addView(R.id.home_widget_days, cell)
                    continue
                }
                cell.setTextViewText(R.id.home_widget_day_label, names[day.date.dayOfWeek.value - 1])
                cell.setTextColor(
                    R.id.home_widget_day_label,
                    context.getColor(
                        if (day.state == HomeWidgetDayState.TODAY) R.color.wid1_primary else R.color.wid1_text_secondary,
                    ),
                )
                val done = day.state == HomeWidgetDayState.DONE
                cell.setViewVisibility(R.id.home_widget_day_check, if (done) View.VISIBLE else View.GONE)
                cell.setTextViewText(R.id.home_widget_day_number, if (done) "" else day.date.dayOfMonth.toString())
                cell.setTextColor(
                    R.id.home_widget_day_number,
                    context.getColor(
                        when (day.state) {
                            HomeWidgetDayState.TODAY -> R.color.wid1_primary
                            HomeWidgetDayState.PAST -> R.color.wid1_text_primary
                            else -> R.color.wid1_text_secondary
                        },
                    ),
                )
                views.addView(R.id.home_widget_days, cell)
            }
        }

        internal fun streakSummary(context: Context, display: HomeWidgetDisplay): String =
            context.resources.getQuantityString(R.plurals.wid1_streak_summary, display.streakDays, display.streakDays)

        internal fun goalSummary(context: Context, display: HomeWidgetDisplay): String {
            val target = display.goalTarget ?: return context.getString(R.string.wid1_goal_unset)
            return context.getString(R.string.wid1_goal_summary, display.goalDone, target)
        }
    }
}

/** 2×2 streak: the flame, the count and "Day streak". */
class StreakWidgetSmall : HomeWidgetProvider() {
    override val layout = R.layout.wid1_streak_small
    override val target = HomeWidgetChannel.TARGET_STREAK

    override fun bind(context: Context, views: RemoteViews, display: HomeWidgetDisplay) {
        views.setTextViewText(R.id.home_widget_count, display.streakDays.toString())
        views.setTextViewText(R.id.home_widget_title, context.getString(R.string.wid1_streak_title))
        views.setContentDescription(R.id.home_widget_root, streakSummary(context, display))
    }
}

/** Wide streak: the flame, the count and "Day streak", over the week's seven marks with weekday names. */
class StreakWidget : HomeWidgetProvider() {
    override val layout = R.layout.wid1_streak_wide
    override val target = HomeWidgetChannel.TARGET_STREAK

    override fun bind(context: Context, views: RemoteViews, display: HomeWidgetDisplay) {
        views.setTextViewText(R.id.home_widget_count, display.streakDays.toString())
        views.setTextViewText(R.id.home_widget_title, context.getString(R.string.wid1_streak_title))
        bindDays(context, views, display, R.layout.wid1_day_cell, withLabels = true)
        views.setContentDescription(R.id.home_widget_root, streakSummary(context, display))
    }
}

/** 2×2 weekly goal: "Weekly goal", done/target and seven small marks. */
class WeeklyGoalWidgetSmall : HomeWidgetProvider() {
    override val layout = R.layout.wid1_goal_small
    override val target = HomeWidgetChannel.TARGET_HOME

    override fun bind(context: Context, views: RemoteViews, display: HomeWidgetDisplay) {
        bindGoal(context, views, display)
        bindDays(context, views, display, R.layout.wid1_day_dot, withLabels = false)
    }
}

/** Wide weekly goal: Home's card, "Weekly goal" and done/target over the week's seven day numbers. */
class WeeklyGoalWidget : HomeWidgetProvider() {
    override val layout = R.layout.wid1_goal_wide
    override val target = HomeWidgetChannel.TARGET_HOME

    override fun bind(context: Context, views: RemoteViews, display: HomeWidgetDisplay) {
        bindGoal(context, views, display)
        bindDays(context, views, display, R.layout.wid1_day_cell, withLabels = true)
    }
}

private fun bindGoal(context: Context, views: RemoteViews, display: HomeWidgetDisplay) {
    views.setTextViewText(R.id.home_widget_title, context.getString(R.string.wid1_goal_title))
    val target = display.goalTarget
    views.setTextViewText(R.id.home_widget_count, if (target == null) "–" else display.goalDone.toString())
    views.setTextViewText(R.id.home_widget_total, if (target == null) "" else "/$target")
    views.setContentDescription(R.id.home_widget_root, HomeWidgetProvider.goalSummary(context, display))
}

package com.azm.fit

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * WID1 (D-055 C46): the device-side snapshot the home-screen widgets draw. The app writes it through
 * [HomeWidgetChannel] whenever Home's streak or weekly goal changes; the widgets never call the network.
 *
 * Privacy: two numbers and the week's day marks, with the dates that place them and the app language. No name,
 * no account id, no health or body data. Cleared at sign-out.
 *
 * @property asOf the streak's own "today" (`metrics_current_streak().as_of_date`).
 * @property streakDays the current streak on [asOf].
 * @property streakDoneToday whether [asOf] itself already counts (`completed_today`).
 * @property goalTarget the weekly goal, or null when the profile has none.
 * @property goalDone the week's count exactly as Home shows it.
 * @property weekStart the first date of the week [doneMarks] covers.
 * @property firstWeekday the week's first day (`java.time.DayOfWeek` value, Monday = 1 … Sunday = 7).
 * @property doneMarks seven flags from [weekStart]: a day with a counted session.
 * @property language `ar` or `en`, the app's language when the snapshot was written.
 */
data class HomeWidgetSnapshot(
    val asOf: LocalDate,
    val streakDays: Int,
    val streakDoneToday: Boolean,
    val goalTarget: Int?,
    val goalDone: Int,
    val weekStart: LocalDate,
    val firstWeekday: Int,
    val doneMarks: List<Boolean>,
    val language: String,
) {
    companion object {
        const val VERSION = 1

        /** Builds a snapshot from the channel's (or the store's) flat map; null when anything is missing or bad. */
        fun fromMap(values: Map<String, Any?>): HomeWidgetSnapshot? = try {
            if ((values["v"] as? Number)?.toInt() != VERSION) {
                null
            } else {
                val marks = (values["doneMarks"] as? String)?.takeIf { mask ->
                    mask.length == 7 && mask.all { it == '0' || it == '1' }
                } ?: return null
                val firstWeekday = (values["firstWeekday"] as Number).toInt()
                require(firstWeekday in 1..7)
                val language = values["language"] as? String ?: return null
                require(language == "ar" || language == "en")
                HomeWidgetSnapshot(
                    asOf = LocalDate.parse(values["asOf"] as String),
                    streakDays = (values["streakDays"] as Number).toInt().coerceAtLeast(0),
                    streakDoneToday = values["streakDoneToday"] as Boolean,
                    goalTarget = (values["goalTarget"] as? Number)?.toInt()?.takeIf { it in 1..7 },
                    goalDone = (values["goalDone"] as Number).toInt().coerceIn(0, 7),
                    weekStart = LocalDate.parse(values["weekStart"] as String),
                    firstWeekday = firstWeekday,
                    doneMarks = marks.map { it == '1' },
                    language = language,
                )
            }
        } catch (_: RuntimeException) {
            null
        }
    }

    /** The flat form the store keeps (the same keys the channel sends). */
    fun toMap(): Map<String, Any?> = mapOf(
        "v" to VERSION,
        "asOf" to asOf.toString(),
        "streakDays" to streakDays,
        "streakDoneToday" to streakDoneToday,
        "goalTarget" to goalTarget,
        "goalDone" to goalDone,
        "weekStart" to weekStart.toString(),
        "firstWeekday" to firstWeekday,
        "doneMarks" to doneMarks.joinToString("") { if (it) "1" else "0" },
        "language" to language,
    )
}

/** How a day mark is drawn: the same four states as Home's week row (`AzmDayChip`). */
enum class HomeWidgetDayState { DONE, TODAY, PAST, UPCOMING }

data class HomeWidgetDay(val date: LocalDate, val state: HomeWidgetDayState)

/** What a widget shows on [HomeWidgetDisplay.today]. */
data class HomeWidgetDisplay(
    val today: LocalDate,
    val streakDays: Int,
    val goalTarget: Int?,
    val goalDone: Int,
    val days: List<HomeWidgetDay>,
    val rtl: Boolean,
    val language: String,
) {
    companion object {
        /**
         * Ages [snapshot] to [today] without the network, by the server's rules (BEP2, D-055 C17, D-057):
         *
         * - the streak survives a day after [HomeWidgetSnapshot.asOf] only if that day itself counted; two days
         *   later it is broken (one missed day breaks it, no grace);
         * - a new week starts the goal at zero with empty marks, on the snapshot's first weekday;
         * - a clock behind [HomeWidgetSnapshot.asOf] shows the snapshot as written.
         */
        fun resolve(snapshot: HomeWidgetSnapshot, today: LocalDate): HomeWidgetDisplay {
            val gap = ChronoUnit.DAYS.between(snapshot.asOf, today)
            val streak = when {
                gap <= 0L -> snapshot.streakDays
                gap == 1L && snapshot.streakDoneToday -> snapshot.streakDays
                else -> 0
            }
            val sameWeek = !today.isBefore(snapshot.weekStart) && today.isBefore(snapshot.weekStart.plusDays(7))
            val start = if (sameWeek) snapshot.weekStart else weekStart(today, snapshot.firstWeekday)
            val days = (0 until 7).map { index ->
                val date = start.plusDays(index.toLong())
                val done = sameWeek && snapshot.doneMarks[index]
                HomeWidgetDay(
                    date,
                    when {
                        done -> HomeWidgetDayState.DONE
                        date == today -> HomeWidgetDayState.TODAY
                        date.isBefore(today) -> HomeWidgetDayState.PAST
                        else -> HomeWidgetDayState.UPCOMING
                    },
                )
            }
            return HomeWidgetDisplay(
                today = today,
                streakDays = streak,
                goalTarget = snapshot.goalTarget,
                goalDone = if (sameWeek) snapshot.goalDone else 0,
                days = days,
                rtl = snapshot.language == "ar",
                language = snapshot.language,
            )
        }

        /** The first date of the week holding [date], the week starting on [firstWeekday] (Monday = 1). */
        fun weekStart(date: LocalDate, firstWeekday: Int): LocalDate {
            val back = (date.dayOfWeek.value - DayOfWeek.of(firstWeekday).value + 7) % 7
            return date.minusDays(back.toLong())
        }
    }
}

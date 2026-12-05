package com.azm.fit

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** WID1 (D-055 C46): the widget snapshot's parsing and how a widget ages it to today without the app. */
class HomeWidgetSnapshotTest {
    private fun values(vararg overrides: Pair<String, Any?>): Map<String, Any?> = mapOf<String, Any?>(
        "v" to 1,
        "asOf" to "2026-09-02",
        "streakDays" to 3,
        "streakDoneToday" to true,
        "goalTarget" to 4,
        "goalDone" to 2,
        "weekStart" to "2026-08-30",
        "firstWeekday" to 7,
        "doneMarks" to "0011000",
        "language" to "ar",
    ) + overrides

    private fun snapshot(vararg overrides: Pair<String, Any?>) = HomeWidgetSnapshot.fromMap(values(*overrides))!!

    @Test
    fun `parses the channel map and writes the same keys back`() {
        val snapshot = snapshot()
        assertEquals(LocalDate.of(2026, 9, 2), snapshot.asOf)
        assertEquals(listOf(false, false, true, true, false, false, false), snapshot.doneMarks)
        assertEquals(values(), snapshot.toMap())
        // Dart may send a 64-bit integer for any int.
        assertEquals(3, HomeWidgetSnapshot.fromMap(values("streakDays" to 3L))!!.streakDays)
    }

    @Test
    fun `refuses anything malformed`() {
        val bad = listOf(
            "v" to 2,
            "v" to null,
            "asOf" to "02/09/2026",
            "doneMarks" to "001100",
            "doneMarks" to "00110a0",
            "firstWeekday" to 0,
            "language" to "fr",
            "streakDoneToday" to "yes",
        )
        for (pair in bad) assertNull(pair.toString(), HomeWidgetSnapshot.fromMap(values(pair)))
        assertNull(HomeWidgetSnapshot.fromMap(emptyMap()))
    }

    @Test
    fun `no goal and out-of-range figures are made safe`() {
        assertNull(snapshot("goalTarget" to null).goalTarget)
        assertNull(snapshot("goalTarget" to 9).goalTarget)
        assertEquals(0, snapshot("streakDays" to -2).streakDays)
        assertEquals(7, snapshot("goalDone" to 12).goalDone)
    }

    @Test
    fun `same day shows the snapshot with today's mark state`() {
        val display = HomeWidgetDisplay.resolve(snapshot(), LocalDate.of(2026, 9, 2))
        assertEquals(3, display.streakDays)
        assertEquals(2, display.goalDone)
        assertEquals(4, display.goalTarget)
        assertTrue(display.rtl)
        assertEquals(LocalDate.of(2026, 8, 30), display.days.first().date)
        assertEquals(
            listOf(
                HomeWidgetDayState.PAST,
                HomeWidgetDayState.PAST,
                HomeWidgetDayState.DONE,
                HomeWidgetDayState.DONE,
                HomeWidgetDayState.UPCOMING,
                HomeWidgetDayState.UPCOMING,
                HomeWidgetDayState.UPCOMING,
            ),
            display.days.map { it.state },
        )
    }

    @Test
    fun `the streak lives one more day only if its last day counted`() {
        val nextDay = LocalDate.of(2026, 9, 3)
        assertEquals(3, HomeWidgetDisplay.resolve(snapshot(), nextDay).streakDays)
        assertEquals(0, HomeWidgetDisplay.resolve(snapshot("streakDoneToday" to false), nextDay).streakDays)
        // Two days on, a day was missed: broken (D-055 C17, no grace).
        assertEquals(0, HomeWidgetDisplay.resolve(snapshot(), LocalDate.of(2026, 9, 4)).streakDays)
        // A clock behind the snapshot shows it as written.
        assertEquals(3, HomeWidgetDisplay.resolve(snapshot(), LocalDate.of(2026, 9, 1)).streakDays)
    }

    @Test
    fun `today is ringed when not yet done`() {
        val display = HomeWidgetDisplay.resolve(snapshot(), LocalDate.of(2026, 9, 3))
        assertEquals(HomeWidgetDayState.TODAY, display.days[4].state)
        assertEquals(HomeWidgetDayState.DONE, display.days[3].state)
    }

    @Test
    fun `a new week starts the goal at zero on the same first weekday`() {
        val sunday = LocalDate.of(2026, 9, 6)
        val display = HomeWidgetDisplay.resolve(snapshot(), sunday)
        assertEquals(0, display.goalDone)
        assertEquals(sunday, display.days.first().date)
        assertEquals(HomeWidgetDayState.TODAY, display.days.first().state)
        assertTrue(display.days.drop(1).all { it.state == HomeWidgetDayState.UPCOMING })
    }

    @Test
    fun `week start for every first weekday`() {
        val wednesday = LocalDate.of(2026, 9, 2)
        assertEquals(LocalDate.of(2026, 8, 31), HomeWidgetDisplay.weekStart(wednesday, 1))
        assertEquals(LocalDate.of(2026, 8, 29), HomeWidgetDisplay.weekStart(wednesday, 6))
        assertEquals(LocalDate.of(2026, 8, 30), HomeWidgetDisplay.weekStart(wednesday, 7))
        assertEquals(wednesday, HomeWidgetDisplay.weekStart(wednesday, 3))
    }

    @Test
    fun `English is left to right`() {
        assertNotNull(snapshot("language" to "en"))
        assertEquals(false, HomeWidgetDisplay.resolve(snapshot("language" to "en"), LocalDate.of(2026, 9, 2)).rtl)
    }

    @Test
    fun `only the two widget targets are accepted from an intent`() {
        assertEquals("streak", HomeWidgetChannel.TARGET_STREAK)
        assertEquals("home", HomeWidgetChannel.TARGET_HOME)
        assertNull(HomeWidgetChannel.targetOf(null))
    }
}

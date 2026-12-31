package com.sagittarix.core

import java.util.Calendar
import java.util.TimeZone
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class WidgetLogicTest {
    @Before
    fun zone() = TimeZone.setDefault(TimeZone.getTimeZone("Europe/Warsaw"))

    private fun at(month: Int, day: Int, hour: Int): Long =
        Calendar.getInstance().apply { clear(); set(2026, month - 1, day, hour, 0) }.timeInMillis

    @Test
    fun `days follow the calendar, also over a time change`() {
        assertEquals(1, WidgetLogic.days(at(12, 30, 23), at(12, 31, 1)))
        assertEquals(1, WidgetLogic.days(at(3, 28, 12), at(3, 29, 12))) // 23 hours
        assertEquals(1, WidgetLogic.days(at(10, 24, 12), at(10, 25, 12))) // 25 hours
        assertEquals(at(3, 30, 0), WidgetLogic.midnight(at(3, 29, 12), 1))
    }

    @Test
    fun `another phrase is never the current one`() {
        val weights = mapOf("a" to 1.0, "b" to 1.0, "never" to 0.0)
        repeat(50) { assertEquals("b", WidgetLogic.other(weights, "a", Random(it))) }
        assertNull(WidgetLogic.other(mapOf("a" to 1.0), "a"))
    }

    @Test
    fun `a yes is rare and a no is most likely`() {
        val random = Random(1)
        val counts = List(10_000) { WidgetLogic.answer(random) }.groupingBy { it }.eachCount()
        assertEquals(setOf("yes", "no", "edge", "ruin"), counts.keys)
        assertTrue(counts.getValue("yes") in 850..1150)
        assertTrue(counts.getValue("no") in 5700..6300)
    }
}

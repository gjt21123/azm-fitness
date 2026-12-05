package com.azm.fit

import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.units.Energy
import java.time.Instant
import java.time.ZoneId

/**
 * HC1 (RFC-0006 §B, D-047): one confirmed AZM workout as the channel receives it from Dart's outbox entry.
 * Pure mapping, unit-tested on the JVM (`HealthConnectRecordsTest`).
 */
data class HealthConnectWorkout(
    val sessionRecordId: String,
    val caloriesRecordId: String,
    val start: Instant,
    val end: Instant,
    val title: String,
    val activeKcal: Int?,
) {
    companion object {
        /** §E.3: a later correction would send 2. */
        const val RECORD_VERSION = 1L

        /** `ActiveCaloriesBurnedRecord.energy`'s valid range ends at 10 000 kcal. */
        const val MAX_KCAL = 10_000

        /** Reads the `write` call's arguments; null when one is missing or malformed. */
        fun fromArguments(arguments: Map<*, *>): HealthConnectWorkout? {
            val sessionId = arguments["sessionRecordId"] as? String ?: return null
            val caloriesId = arguments["caloriesRecordId"] as? String ?: return null
            val start = (arguments["startEpochMillis"] as? Number)?.toLong() ?: return null
            val end = (arguments["endEpochMillis"] as? Number)?.toLong() ?: return null
            val title = arguments["title"] as? String ?: return null
            val kcal = (arguments["activeKcal"] as? Number)?.toInt()
            return HealthConnectWorkout(
                sessionRecordId = sessionId,
                caloriesRecordId = caloriesId,
                start = Instant.ofEpochMilli(start),
                end = Instant.ofEpochMilli(end),
                title = title,
                activeKcal = kcal,
            )
        }
    }

    /** §B.2: the end must be after the start; otherwise nothing is written. */
    val isValid: Boolean get() = end.isAfter(start)

    /**
     * §B.1/§B.2: the exercise session and, with an estimate (1–10 000 kcal, §B.4), the active-calorie record over
     * the same span. Zone offsets are the device's for each instant; metadata says the user started and ended the
     * recording on this phone, with the upsert key and version 1 (§E.3).
     */
    fun toRecords(device: Device, zone: ZoneId): List<Record> {
        val rules = zone.rules
        val startOffset = rules.getOffset(start)
        val endOffset = rules.getOffset(end)
        val session = ExerciseSessionRecord(
            startTime = start,
            startZoneOffset = startOffset,
            endTime = end,
            endZoneOffset = endOffset,
            metadata = Metadata.activelyRecorded(
                device = device,
                clientRecordId = sessionRecordId,
                clientRecordVersion = RECORD_VERSION,
            ),
            exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_CALISTHENICS,
            title = title,
        )
        val kcal = activeKcal?.coerceAtMost(MAX_KCAL)?.takeIf { it >= 1 } ?: return listOf(session)
        val calories = ActiveCaloriesBurnedRecord(
            startTime = start,
            startZoneOffset = startOffset,
            endTime = end,
            endZoneOffset = endOffset,
            energy = Energy.kilocalories(kcal.toDouble()),
            metadata = Metadata.activelyRecorded(
                device = device,
                clientRecordId = caloriesRecordId,
                clientRecordVersion = RECORD_VERSION,
            ),
        )
        return listOf(session, calories)
    }
}

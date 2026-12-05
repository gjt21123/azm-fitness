package com.azm.fit

import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.testing.FakeHealthConnectClient
import androidx.health.connect.client.testing.FakePermissionController
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * HC1 criterion 6 (RFC-0006 §B.2, §E.3, §F.1): the two records' fields, the replay upsert and the scoped deletion,
 * against Jetpack's `FakeHealthConnectClient` (connect-testing, test-only).
 */
class HealthConnectRecordsTest {
    private val riyadh = ZoneId.of("Asia/Riyadh")
    private val phone = Device(type = Device.TYPE_PHONE, manufacturer = "AZM", model = "Test")
    private val start = Instant.parse("2026-10-23T15:02:11Z")
    private val end = Instant.parse("2026-10-23T15:31:40Z")
    private val farFuture = TimeRangeFilter.before(Instant.parse("2030-01-01T00:00:00Z"))

    private fun workout(kcal: Int? = 82) = HealthConnectWorkout(
        sessionRecordId = "azm-session-cs-1",
        caloriesRecordId = "azm-kcal-cs-1",
        start = start,
        end = end,
        title = "Full body · Day 3",
        activeKcal = kcal,
    )

    private fun permissions(grantCalories: Boolean = true) = FakePermissionController(grantAll = false).apply {
        grantPermission(HealthPermission.getWritePermission(ExerciseSessionRecord::class))
        if (grantCalories) grantPermission(HealthPermission.getWritePermission(ActiveCaloriesBurnedRecord::class))
    }

    private suspend fun FakeHealthConnectClient.sessions() =
        readRecords(ReadRecordsRequest(ExerciseSessionRecord::class, farFuture)).records

    private suspend fun FakeHealthConnectClient.calories() =
        readRecords(ReadRecordsRequest(ActiveCaloriesBurnedRecord::class, farFuture)).records

    @Test
    fun `the session record carries the B2 mapping`() {
        val records = workout().toRecords(phone, riyadh)
        assertEquals(2, records.size)
        val session = records[0] as ExerciseSessionRecord
        assertEquals(start, session.startTime)
        assertEquals(end, session.endTime)
        assertEquals(ZoneOffset.ofHours(3), session.startZoneOffset)
        assertEquals(ZoneOffset.ofHours(3), session.endZoneOffset)
        assertEquals(13, session.exerciseType)
        assertEquals(ExerciseSessionRecord.EXERCISE_TYPE_CALISTHENICS, session.exerciseType)
        assertEquals("Full body · Day 3", session.title)
        assertNull(session.notes)
        assertTrue(session.segments.isEmpty())
        assertTrue(session.laps.isEmpty())
        assertEquals(Metadata.RECORDING_METHOD_ACTIVELY_RECORDED, session.metadata.recordingMethod)
        assertEquals("azm-session-cs-1", session.metadata.clientRecordId)
        assertEquals(1L, session.metadata.clientRecordVersion)
        assertEquals(Device.TYPE_PHONE, session.metadata.device?.type)
    }

    @Test
    fun `the calorie record is active energy over the same span`() {
        val calories = workout().toRecords(phone, riyadh)[1] as ActiveCaloriesBurnedRecord
        assertEquals(start, calories.startTime)
        assertEquals(end, calories.endTime)
        assertEquals(82.0, calories.energy.inKilocalories, 0.0001)
        assertEquals("azm-kcal-cs-1", calories.metadata.clientRecordId)
        assertEquals(1L, calories.metadata.clientRecordVersion)
        assertEquals(Metadata.RECORDING_METHOD_ACTIVELY_RECORDED, calories.metadata.recordingMethod)
    }

    @Test
    fun `no estimate means no calorie record, and the estimate is clamped`() {
        assertEquals(1, workout(kcal = null).toRecords(phone, riyadh).size)
        assertEquals(1, workout(kcal = 0).toRecords(phone, riyadh).size)
        val clamped = workout(kcal = 20_000).toRecords(phone, riyadh)[1] as ActiveCaloriesBurnedRecord
        assertEquals(10_000.0, clamped.energy.inKilocalories, 0.0001)
    }

    @Test
    fun `arguments from Dart are read and validated`() {
        val parsed = HealthConnectWorkout.fromArguments(
            mapOf(
                "sessionRecordId" to "azm-session-a",
                "caloriesRecordId" to "azm-kcal-a",
                "startEpochMillis" to start.toEpochMilli(),
                "endEpochMillis" to end.toEpochMilli(),
                "title" to "W",
                "activeKcal" to null,
            ),
        )!!
        assertEquals(start, parsed.start)
        assertNull(parsed.activeKcal)
        assertTrue(parsed.isValid)
        assertNull(HealthConnectWorkout.fromArguments(mapOf("title" to "W")))
        assertTrue(!parsed.copy(end = start).isValid)
    }

    @Test
    fun `a replayed insert leaves one record of each`() = runTest {
        val client = FakeHealthConnectClient(permissionController = permissions())
        val gateway = HealthConnectGateway(client, phone) { riyadh }
        gateway.write(workout())
        gateway.write(workout())
        assertEquals(1, client.sessions().size)
        assertEquals(1, client.calories().size)
    }

    @Test
    fun `calories not granted writes the session alone`() = runTest {
        val client = FakeHealthConnectClient(permissionController = permissions(grantCalories = false))
        val gateway = HealthConnectGateway(client, phone) { riyadh }
        gateway.write(workout())
        assertEquals(1, client.sessions().size)
        assertEquals(0, client.calories().size)
    }

    @Test
    fun `only the six permissions are asked`() = runTest {
        // HC2 (RFC-0006 A1 §C.1): the two workout writes plus weight and height, read and write.
        assertEquals(
            setOf(
                "android.permission.health.WRITE_EXERCISE",
                "android.permission.health.WRITE_ACTIVE_CALORIES_BURNED",
                "android.permission.health.READ_WEIGHT",
                "android.permission.health.WRITE_WEIGHT",
                "android.permission.health.READ_HEIGHT",
                "android.permission.health.WRITE_HEIGHT",
            ),
            HealthConnectGateway.PERMISSIONS,
        )
    }

    /**
     * The scoping to AZM's own records is Health Connect's ("automatically filtered to Record belonging to the
     * calling application"); `FakeHealthConnectClient` 1.0.0-alpha03 does not model it (it deletes every package's
     * records in the range), so that half is proven on a device (DV3, Health Connect test case 10).
     */
    @Test
    fun `deleting all removes AZM's sessions and calories of all time`() = runTest {
        val client = FakeHealthConnectClient(packageName = "com.azm.fit", permissionController = permissions())
        val gateway = HealthConnectGateway(client, phone) { riyadh }
        gateway.write(workout())
        gateway.write(
            workout().copy(
                sessionRecordId = "azm-session-old",
                caloriesRecordId = "azm-kcal-old",
                start = Instant.parse("2024-01-01T08:00:00Z"),
                end = Instant.parse("2024-01-01T08:30:00Z"),
            ),
        )
        assertEquals(2, client.sessions().size)
        assertEquals(2, client.calories().size)

        gateway.deleteAllRecords()

        assertEquals(0, client.sessions().size)
        assertEquals(0, client.calories().size)
    }
}

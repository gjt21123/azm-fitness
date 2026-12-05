package com.azm.fit

import androidx.health.connect.client.records.HeightRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.testing.FakeHealthConnectClient
import androidx.health.connect.client.testing.FakePermissionController
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Mass
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * HC2 criterion 10 (RFC-0006 A1 §C.3, §C.4, §D.1): the weight and height records and their metadata, the versioned
 * upsert, `getChanges` paging and the origin filter, against Jetpack's `FakeHealthConnectClient` (test-only).
 */
class HealthConnectBodyTest {
    private val riyadh = ZoneId.of("Asia/Riyadh")
    private val phone = Device(type = Device.TYPE_PHONE, manufacturer = "AZM", model = "Test")
    private val azm = "com.azm.fit"
    private val scale = "com.example.scale"
    private val at = Instant.parse("2026-10-29T06:15:00Z")
    private val farFuture = TimeRangeFilter.before(Instant.parse("2030-01-01T00:00:00Z"))

    private fun weight(kg: Double = 72.35, version: Long = 1_000L) = HealthConnectBodyWrite(
        type = HealthConnectBodyType.WEIGHT,
        clientRecordId = "azm-weight-2026-10-29",
        version = version,
        time = at,
        value = kg,
    )

    private fun client() = FakeHealthConnectClient(
        packageName = azm,
        permissionController = FakePermissionController(grantAll = true),
    )

    private suspend fun FakeHealthConnectClient.weights() =
        readRecords(ReadRecordsRequest(WeightRecord::class, farFuture)).records

    /** A record another app (a smart scale) saved. */
    private suspend fun FakeHealthConnectClient.insertFromScale(kg: Double, time: Instant = at) {
        setPackageName(scale)
        insertRecords(
            listOf(
                WeightRecord(
                    time = time,
                    zoneOffset = ZoneOffset.UTC,
                    weight = Mass.kilograms(kg),
                    metadata = Metadata.manualEntry(),
                ),
            ),
        )
        setPackageName(azm)
    }

    @Test
    fun `a weight is a manual entry in kilograms with the day id and the save version`() {
        val record = weight().toRecord(phone, riyadh) as WeightRecord
        assertEquals(at, record.time)
        assertEquals(ZoneOffset.ofHours(3), record.zoneOffset)
        assertEquals(72.35, record.weight.inKilograms, 0.0001)
        assertEquals(Metadata.RECORDING_METHOD_MANUAL_ENTRY, record.metadata.recordingMethod)
        assertEquals("azm-weight-2026-10-29", record.metadata.clientRecordId)
        assertEquals(1_000L, record.metadata.clientRecordVersion)
    }

    @Test
    fun `a height is a manual entry in metres`() {
        val record = HealthConnectBodyWrite(
            type = HealthConnectBodyType.HEIGHT,
            clientRecordId = "azm-height-2026-10-29",
            version = 5L,
            time = at,
            value = 1.755,
        ).toRecord(phone, riyadh) as HeightRecord
        assertEquals(1.755, record.height.inMeters, 0.0001)
        assertEquals(Metadata.RECORDING_METHOD_MANUAL_ENTRY, record.metadata.recordingMethod)
        assertEquals("azm-height-2026-10-29", record.metadata.clientRecordId)
    }

    @Test
    fun `arguments from Dart are read and validated`() {
        val parsed = HealthConnectBodyWrite.fromArguments(
            mapOf(
                "type" to "weight",
                "clientRecordId" to "azm-weight-2026-10-29",
                "version" to 1_761_718_500_000L,
                "timeEpochMillis" to at.toEpochMilli(),
                "value" to 72.35,
            ),
        )!!
        assertEquals(HealthConnectBodyType.WEIGHT, parsed.type)
        assertTrue(parsed.isValid)
        assertNull(HealthConnectBodyWrite.fromArguments(mapOf("type" to "body_fat")))
        assertFalse(parsed.copy(value = 0.0).isValid)
        assertFalse(parsed.copy(type = HealthConnectBodyType.HEIGHT, value = 4.0).isValid)
    }

    @Test
    fun `a later version of the day replaces it`() = runTest {
        val client = client()
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        gateway.insertBody(weight(kg = 72.35, version = 1_000L))
        gateway.insertBody(weight(kg = 71.9, version = 2_000L))
        val weights = client.weights()
        assertEquals(1, weights.size)
        assertEquals(71.9, weights.single().weight.inKilograms, 0.0001)
    }

    @Test
    fun `reads drop AZM's own records and keep every other origin`() = runTest {
        val client = client()
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        gateway.insertBody(weight())
        client.insertFromScale(80.4)
        val read = gateway.readBody(HealthConnectBodyType.WEIGHT, Instant.parse("2026-09-29T00:00:00Z"))
        assertEquals(1, read.size)
        assertEquals(scale, read.single()["origin"])
        assertEquals(80.4, read.single()["value"] as Double, 0.0001)
        assertEquals(at.toEpochMilli(), read.single()["timeEpochMillis"])
    }

    @Test
    fun `changes page until hasMore is false and AZM's own upserts never come back`() = runTest {
        val client = client()
        client.pageSizeGetChanges = 1
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        val token = gateway.changesToken(HealthConnectBodyType.WEIGHT)
        gateway.insertBody(weight())
        client.insertFromScale(80.4)
        client.insertFromScale(80.1, time = at.plusSeconds(60))

        var next = token
        val upserts = mutableListOf<Map<String, Any>>()
        var pages = 0
        do {
            val page = gateway.changes(next)
            pages++
            @Suppress("UNCHECKED_CAST")
            upserts += page["upserts"] as List<Map<String, Any>>
            next = page["nextToken"] as String
        } while (page["hasMore"] as Boolean)
        assertEquals(3, pages)
        assertEquals(2, upserts.size)
        assertTrue(upserts.all { it["origin"] == scale })
    }

    @Test
    fun `an expired token is reported`() = runTest {
        val client = client()
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        val token = gateway.changesToken(HealthConnectBodyType.WEIGHT)
        client.expireToken(token)
        assertEquals(true, gateway.changes(token)["tokenExpired"])
    }

    @Test
    fun `a deletion by client id removes only that day`() = runTest {
        val client = client()
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        gateway.insertBody(weight())
        gateway.insertBody(weight().copy(clientRecordId = "azm-weight-2026-10-28", time = at.minusSeconds(86_400)))
        gateway.deleteBodyByClientId(HealthConnectBodyType.WEIGHT, "azm-weight-2026-10-29")
        val left = client.weights()
        assertEquals(1, left.size)
        assertEquals("azm-weight-2026-10-28", left.single().metadata.clientRecordId)
    }

    @Test
    fun `deleting workouts only keeps weight and height`() = runTest {
        val client = client()
        val gateway = HealthConnectGateway(client, phone, azm) { riyadh }
        gateway.insertBody(weight())
        gateway.deleteAllRecords(includeBody = false)
        assertEquals(1, client.weights().size)
        gateway.deleteAllRecords()
        assertEquals(0, client.weights().size)
    }
}

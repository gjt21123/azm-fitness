package com.azm.fit

import androidx.health.connect.client.records.HeightRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.units.Length
import androidx.health.connect.client.units.Mass
import java.time.Instant
import java.time.ZoneId
import kotlin.reflect.KClass

/**
 * HC2 (RFC-0006 A1 §B, §C.3, §D.1, D-057): weight and height. Pure mapping, unit-tested on the JVM
 * (`HealthConnectBodyTest`).
 */
enum class HealthConnectBodyType(val wire: String, val recordClass: KClass<out Record>) {
    WEIGHT("weight", WeightRecord::class),
    HEIGHT("height", HeightRecord::class);

    companion object {
        fun fromWire(value: Any?): HealthConnectBodyType? = entries.firstOrNull { it.wire == value }
    }
}

/** One weight (kg) or height (m) AZM saves, as the channel receives it from Dart's outbox entry. */
data class HealthConnectBodyWrite(
    val type: HealthConnectBodyType,
    val clientRecordId: String,
    val version: Long,
    val time: Instant,
    val value: Double,
) {
    companion object {
        /** Reads the `insertBody` call's arguments; null when one is missing or malformed. */
        fun fromArguments(arguments: Map<*, *>): HealthConnectBodyWrite? {
            val type = HealthConnectBodyType.fromWire(arguments["type"]) ?: return null
            val id = arguments["clientRecordId"] as? String ?: return null
            val version = (arguments["version"] as? Number)?.toLong() ?: return null
            val time = (arguments["timeEpochMillis"] as? Number)?.toLong() ?: return null
            val value = (arguments["value"] as? Number)?.toDouble() ?: return null
            return HealthConnectBodyWrite(type, id, version, Instant.ofEpochMilli(time), value)
        }
    }

    /** Health Connect's own ranges: weight 0–1000 kg, height 0–3 m; AZM's are narrower (Dart checks them). */
    val isValid: Boolean
        get() = clientRecordId.isNotEmpty() && version > 0 && value > 0 &&
            when (type) {
                HealthConnectBodyType.WEIGHT -> value <= 1000
                HealthConnectBodyType.HEIGHT -> value <= 3
            }

    /**
     * §D.1: a typed value is a manual entry; the client record id is one per local day and the version the save's
     * epoch milliseconds, so a later edit of the day replaces it and an older replay does not.
     */
    fun toRecord(device: Device, zone: ZoneId): Record {
        val offset = zone.rules.getOffset(time)
        val metadata = Metadata.manualEntry(clientRecordId = clientRecordId, clientRecordVersion = version, device = device)
        return when (type) {
            HealthConnectBodyType.WEIGHT -> WeightRecord(
                time = time,
                zoneOffset = offset,
                weight = Mass.kilograms(value),
                metadata = metadata,
            )
            HealthConnectBodyType.HEIGHT -> HeightRecord(
                time = time,
                zoneOffset = offset,
                height = Length.meters(value),
                metadata = metadata,
            )
        }
    }
}

/**
 * §C.4: a record read back for Dart, or null for AZM's own records ([ownPackage]) and for anything that is not a
 * weight or height. Only a number, an instant and two ids cross the channel; no free text is read.
 */
fun bodyRecordToMap(record: Record, ownPackage: String): Map<String, Any>? {
    val origin = record.metadata.dataOrigin.packageName
    if (origin == ownPackage) return null
    val (time, value) = when (record) {
        is WeightRecord -> record.time to record.weight.inKilograms
        is HeightRecord -> record.time to record.height.inMeters
        else -> return null
    }
    return mapOf(
        "id" to record.metadata.id,
        "timeEpochMillis" to time.toEpochMilli(),
        "value" to value,
        "origin" to origin,
    )
}

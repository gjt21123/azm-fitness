package com.azm.fit

import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.changes.DeletionChange
import androidx.health.connect.client.changes.UpsertionChange
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeightRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.request.ChangesTokenRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.ZoneId

/**
 * HC1 (RFC-0006 §B–§F) and HC2 (RFC-0006 A1, D-057): every Health Connect call AZM makes, over one
 * [HealthConnectClient]. The channel uses the real client; the JVM tests use `FakeHealthConnectClient`.
 * [ownPackage] is AZM's application id, whose records every read drops (A1 §C.4).
 */
class HealthConnectGateway(
    private val client: HealthConnectClient,
    private val device: Device,
    private val ownPackage: String = APPLICATION_ID,
    private val zone: () -> ZoneId = { ZoneId.systemDefault() },
) {
    companion object {
        /** `applicationId` in `build.gradle.kts`; the channel passes the running package instead. */
        const val APPLICATION_ID = "com.azm.fit"

        /** A1 §C.1: exactly six permissions; no other read, no background or history read. */
        val PERMISSIONS: Set<String> = setOf(
            HealthPermission.getWritePermission(ExerciseSessionRecord::class),
            HealthPermission.getWritePermission(ActiveCaloriesBurnedRecord::class),
            HealthPermission.getReadPermission(WeightRecord::class),
            HealthPermission.getWritePermission(WeightRecord::class),
            HealthPermission.getReadPermission(HeightRecord::class),
            HealthPermission.getWritePermission(HeightRecord::class),
        )

        /** `ReadRecordsRequest`'s default page size; the first read pages until the token is empty. */
        const val PAGE_SIZE = 1000
    }

    suspend fun grantedPermissions(): Set<String> =
        client.permissionController.getGrantedPermissions().intersect(PERMISSIONS)

    /**
     * §B.1: one `insertRecords` call, a transaction of at most two records. `clientRecordId` and version 1 make a
     * replay an ignored upsert (§E.3). The calorie record is left out when its permission is missing (§E.2).
     */
    suspend fun write(workout: HealthConnectWorkout) {
        val granted = grantedPermissions()
        val calories = HealthPermission.getWritePermission(ActiveCaloriesBurnedRecord::class) in granted
        val records = workout.toRecords(device, zone())
        client.insertRecords(if (calories) records else records.filterIsInstance<ExerciseSessionRecord>())
    }

    /**
     * §F.1 and A1 §F: every session and calorie record of all time and, with [includeBody], every weight and height
     * record. Health Connect filters `deleteRecords` by time range to the calling app's own records, so another
     * app's data (including what AZM imported) is never touched.
     */
    suspend fun deleteAllRecords(includeBody: Boolean = true) {
        val allTime = TimeRangeFilter.before(Instant.now().plusSeconds(ONE_DAY_SECONDS))
        client.deleteRecords(ExerciseSessionRecord::class, allTime)
        client.deleteRecords(ActiveCaloriesBurnedRecord::class, allTime)
        if (includeBody) {
            client.deleteRecords(WeightRecord::class, allTime)
            client.deleteRecords(HeightRecord::class, allTime)
        }
    }

    /** A1 §C.3 first read: every [type] record since [since], paged, without AZM's own. */
    suspend fun readBody(type: HealthConnectBodyType, since: Instant): List<Map<String, Any>> {
        val found = mutableListOf<Map<String, Any>>()
        var pageToken: String? = null
        do {
            val filter = TimeRangeFilter.after(since)
            // One concrete request per type: `ReadRecordsRequest<T>` is invariant in its record class.
            val (records, next) = when (type) {
                HealthConnectBodyType.WEIGHT -> client.readRecords(
                    ReadRecordsRequest(WeightRecord::class, filter, pageSize = PAGE_SIZE, pageToken = pageToken),
                ).let { it.records to it.pageToken }
                HealthConnectBodyType.HEIGHT -> client.readRecords(
                    ReadRecordsRequest(HeightRecord::class, filter, pageSize = PAGE_SIZE, pageToken = pageToken),
                ).let { it.records to it.pageToken }
            }
            records.mapNotNullTo(found) { bodyRecordToMap(it, ownPackage) }
            pageToken = next
        } while (!pageToken.isNullOrEmpty())
        return found
    }

    /** A1 §C.3: one token per type, so a revoked type never fails the other. */
    suspend fun changesToken(type: HealthConnectBodyType): String =
        client.getChangesToken(ChangesTokenRequest(recordTypes = setOf(type.recordClass)))

    /**
     * One `getChanges` page. Upsertions of AZM's own records are dropped (§C.4); deletions carry only the record id,
     * which Dart matches against what it imported (§E.2).
     */
    suspend fun changes(token: String): Map<String, Any> {
        val response = client.getChanges(token)
        val upserts = mutableListOf<Map<String, Any>>()
        val deleted = mutableListOf<String>()
        for (change in response.changes) {
            when (change) {
                is UpsertionChange -> bodyRecordToMap(change.record, ownPackage)?.let(upserts::add)
                is DeletionChange -> deleted.add(change.recordId)
            }
        }
        return mapOf(
            "upserts" to upserts,
            "deletedIds" to deleted,
            "nextToken" to response.nextChangesToken,
            "hasMore" to response.hasMore,
            "tokenExpired" to response.changesTokenExpired,
        )
    }

    /** A1 §D.1: the versioned upsert of one day's weight or height. */
    suspend fun insertBody(write: HealthConnectBodyWrite) {
        client.insertRecords(listOf(write.toRecord(device, zone())))
    }

    /** A1 §D.1 removal: AZM's own record of one day, by its client record id. */
    suspend fun deleteBodyByClientId(type: HealthConnectBodyType, clientRecordId: String) {
        client.deleteRecords(type.recordClass, emptyList(), listOf(clientRecordId))
    }

    /** §C.3 step 7. */
    suspend fun revokeAllPermissions() {
        client.permissionController.revokeAllPermissions()
    }
}

private const val ONE_DAY_SECONDS = 86_400L

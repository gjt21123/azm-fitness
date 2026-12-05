package com.azm.fit

import android.content.Context
import android.content.SharedPreferences

/**
 * WID1: where the widget snapshot lives, a private SharedPreferences file of its own (never the Flutter
 * `shared_preferences` file, which holds the session). `allowBackup="false"` and the data-extraction rules
 * already keep every app file out of backups and device transfer.
 */
object HomeWidgetStore {
    private const val FILE = "azm_home_widget"

    private val INT_KEYS = setOf("v", "streakDays", "goalTarget", "goalDone", "firstWeekday")
    private val BOOLEAN_KEYS = setOf("streakDoneToday")
    private val STRING_KEYS = setOf("asOf", "weekStart", "doneMarks", "language")

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun read(context: Context): HomeWidgetSnapshot? {
        val prefs = prefs(context)
        if (!prefs.contains("v")) return null
        val values = mutableMapOf<String, Any?>()
        for (key in INT_KEYS) if (prefs.contains(key)) values[key] = prefs.getInt(key, 0)
        for (key in BOOLEAN_KEYS) if (prefs.contains(key)) values[key] = prefs.getBoolean(key, false)
        for (key in STRING_KEYS) values[key] = prefs.getString(key, null)
        return HomeWidgetSnapshot.fromMap(values)
    }

    /** Replaces the stored snapshot; `commit` so the widgets read the new values right after. */
    fun write(context: Context, snapshot: HomeWidgetSnapshot) {
        val editor = prefs(context).edit().clear()
        for ((key, value) in snapshot.toMap()) {
            when (value) {
                null -> Unit
                is Int -> editor.putInt(key, value)
                is Boolean -> editor.putBoolean(key, value)
                is String -> editor.putString(key, value)
                else -> throw IllegalArgumentException("unexpected snapshot value for $key")
            }
        }
        editor.commit()
    }

    fun clear(context: Context) {
        prefs(context).edit().clear().commit()
    }
}

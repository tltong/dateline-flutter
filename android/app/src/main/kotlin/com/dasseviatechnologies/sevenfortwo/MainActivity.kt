package com.dasseviatechnologies.sevenfortwo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import java.security.MessageDigest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dateline/notifications")
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences("dateline_notification_consent", MODE_PRIVATE)
                when (call.method) {
                    "clear" -> {
                        getSystemService(NotificationManager::class.java).cancelAll()
                        result.success(null)
                    }
                    "consentFor" -> {
                        val uid = call.arguments as? String
                        result.success(uid != null && prefs.getString("owner_hash", null) == ownerHash(uid))
                    }
                    "setConsent" -> {
                        val uid = call.arguments as? String
                        val edit = prefs.edit()
                        if (uid == null) edit.remove("owner_hash")
                        else edit.putString("owner_hash", ownerHash(uid))
                        // Persist before returning so a killed process cannot inherit consent.
                        if (edit.commit()) result.success(null)
                        else result.error("consent-unavailable", "Could not save notification preference.", null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ownerHash(uid: String): String =
        MessageDigest.getInstance("SHA-256").digest(uid.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "dateline_updates",
                "Date updates",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Date activity and reminders"
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}

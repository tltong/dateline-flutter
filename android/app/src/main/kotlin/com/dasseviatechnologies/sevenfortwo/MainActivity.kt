package com.dasseviatechnologies.sevenfortwo

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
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
    private var permissionResult: MethodChannel.Result? = null
    private var livenessResult: MethodChannel.Result? = null
    private val permissionCode = 6041
    private val livenessCode = 6042

    private fun installMediaChannel(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "dateline/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "cameraPermission" -> {
                        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else if (permissionResult != null) {
                            result.success(false)
                        } else {
                            permissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.CAMERA), permissionCode)
                        }
                    }
                    "liveness" -> {
                        val session = PendingLiveness.parse(call.arguments as? Map<*, *>)
                        if (session == null || livenessResult != null ||
                            checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED ||
                            !PendingLiveness.put(session)) {
                            result.success("unavailable")
                        } else {
                            livenessResult = result
                            try {
                                startActivityForResult(Intent(this, LivenessActivity::class.java), livenessCode)
                            } catch (_: RuntimeException) {
                                PendingLiveness.clear()
                                livenessResult = null
                                result.success("unavailable")
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionCode) {
            permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permissionResult = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == livenessCode) {
            PendingLiveness.clear()
            livenessResult?.success(when (resultCode) {
                Activity.RESULT_OK -> "complete"
                Activity.RESULT_CANCELED -> "cancelled"
                else -> "unavailable"
            })
            livenessResult = null
        }
    }

    override fun onDestroy() {
        PendingLiveness.clear()
        permissionResult?.success(false)
        permissionResult = null
        livenessResult?.success("cancelled")
        livenessResult = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        installMediaChannel(flutterEngine)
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

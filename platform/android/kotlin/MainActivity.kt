package br.com.meuremedio.meu_remedio

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    /** Se a tela estava bloqueada quando o alarme abriu o app. */
    private var lockedAtAlarm = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockIfAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockIfAlarm(intent)
    }

    /** Aberto pela notificação de dose (inclusive em tela cheia): mostra sobre a tela bloqueada. */
    private fun showOverLockIfAlarm(i: Intent?) {
        if (i?.action == "SELECT_NOTIFICATION") {
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            lockedAtAlarm = km.isKeyguardLocked
            setOverLock(true)
        }
    }

    private fun setOverLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        }
    }

    override fun onStop() {
        super.onStop()
        setOverLock(false)
    }

    private fun appDetails() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    private fun open(i: Intent, fallback: Intent? = null) {
        try {
            startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            if (fallback != null) startActivity(fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "meu_remedio/sistema").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        open(
                            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")),
                            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        )
                        result.success(true)
                    }
                    "isPowerSaveMode" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isPowerSaveMode)
                    }
                    "canUseFullScreenIntent" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            val nm = getSystemService(NotificationManager::class.java)
                            result.success(nm.canUseFullScreenIntent())
                        } else result.success(true)
                    }
                    "openFullScreenIntentSettings" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            open(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")), appDetails())
                        } else open(appDetails())
                        result.success(true)
                    }
                    "openNotificationSettings" -> {
                        open(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName), appDetails())
                        result.success(true)
                    }
                    "openAppDetails" -> {
                        open(appDetails())
                        result.success(true)
                    }
                    "manufacturer" -> result.success(Build.MANUFACTURER ?: "")
                    "isKeyguardLocked" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        result.success(km.isKeyguardLocked)
                    }
                    "setShowOverLockScreen" -> {
                        setOverLock(call.arguments as? Boolean ?: false)
                        result.success(true)
                    }
                    "wasLockedAtAlarm" -> {
                        result.success(lockedAtAlarm)
                        lockedAtAlarm = false
                    }
                    "moveToBack" -> {
                        setOverLock(false)
                        moveTaskToBack(true)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("erro", e.message, null)
            }
        }
    }
}

package br.com.meuremedio.meu_remedio

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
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

    /** Prévia do som dos lembretes (tela de Ajustes). */
    private var player: MediaPlayer? = null

    private fun stopSound() {
        player?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (_: Exception) {
            }
            it.release()
        }
        player = null
    }

    private fun playSound(name: String, alarm: Boolean): Boolean {
        stopSound()
        val id = resources.getIdentifier(name, "raw", packageName)
        if (id == 0) return false
        val usage = if (alarm) AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_NOTIFICATION
        val attrs = AudioAttributes.Builder()
            .setUsage(usage)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val afd = resources.openRawResourceFd(id) ?: return false
        val mp = MediaPlayer()
        mp.setAudioAttributes(attrs)
        mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
        afd.close()
        mp.setOnCompletionListener { stopSound() }
        mp.prepare()
        mp.start()
        player = mp
        return true
    }

    override fun onDestroy() {
        stopSound()
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockIfAlarm(intent)
        AguaBridge.aoAbrir(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockIfAlarm(intent)
        AguaBridge.aoAbrir(intent)
    }

    /** Aberto pela notificação de dose (inclusive em tela cheia): mostra sobre a tela bloqueada. */
    private fun showOverLockIfAlarm(i: Intent?) {
        if (i?.action == "SELECT_NOTIFICATION") {
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            lockedAtAlarm = km.isKeyguardLocked
            setOverLock(true)
            // Bloqueio sem senha (só deslizar): tira o bloqueio para a dose ficar
            // na frente, como fazem os apps de alarme. Com senha, a tela da dose
            // continua aparecendo por cima do bloqueio, sem pedir a senha.
            if (lockedAtAlarm && !km.isKeyguardSecure && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try { km.requestDismissKeyguard(this, null) } catch (_: Exception) {}
            }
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

    /**
     * Abre a tela de "inicialização automática" de fabricantes que impedem um
     * app fechado de acordar sozinho (Asus, Xiaomi, Oppo, Vivo, Huawei). Sem
     * essa liberação o alarme dispara, mas o lembrete não aparece. Se nenhuma
     * tela conhecida existir, abre os detalhes do app.
     */
    private fun openAutoStart(): Boolean {
        val candidates = listOf(
            Intent().setComponent(ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.autostart.AutoStartActivity")),
            Intent().setComponent(ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.entry.FunctionActivity"))
                .setData(Uri.parse("mobilemanager://function/entry/AutoStart")),
            Intent().setComponent(ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")),
            Intent().setComponent(ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity")),
            Intent().setComponent(ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity")),
            Intent().setComponent(ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity")),
            Intent().setComponent(ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity")),
        )
        for (i in candidates) {
            try {
                startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
            }
        }
        open(appDetails())
        return false
    }

    /** Tudo o que o Android diz sobre a entrega das notificações do app. */
    private fun notifDiag(): Map<String, Any?> {
        val nm = getSystemService(NotificationManager::class.java)
        val out = HashMap<String, Any?>()
        out["sdk"] = Build.VERSION.SDK_INT
        out["maker"] = Build.MANUFACTURER ?: ""
        out["enabled"] = nm.areNotificationsEnabled()
        out["filter"] = nm.currentInterruptionFilter
        if (Build.VERSION.SDK_INT >= 29) out["paused"] = nm.areNotificationsPaused()
        if (Build.VERSION.SDK_INT >= 33) {
            out["permission"] = checkSelfPermission("android.permission.POST_NOTIFICATIONS") ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
        }
        if (Build.VERSION.SDK_INT >= 28) {
            try {
                val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                out["bgRestricted"] = am.isBackgroundRestricted
            } catch (_: Exception) {
            }
            try {
                val us = getSystemService(Context.USAGE_STATS_SERVICE) as android.app.usage.UsageStatsManager
                out["bucket"] = us.appStandbyBucket
            } catch (_: Exception) {
            }
        }
        if (Build.VERSION.SDK_INT >= 26) {
            val chans = HashMap<String, Int>()
            val lock = HashMap<String, Int>()
            for (c in nm.notificationChannels) {
                var imp = c.importance
                if (Build.VERSION.SDK_INT >= 28 && c.group != null) {
                    try {
                        val g = nm.getNotificationChannelGroup(c.group)
                        if (g != null && g.isBlocked) imp = 0
                    } catch (_: Exception) {
                    }
                }
                chans[c.id] = imp
                lock[c.id] = c.lockscreenVisibility
            }
            out["channels"] = chans
            out["lockVis"] = lock
        }
        if (Build.VERSION.SDK_INT >= 34) {
            try {
                out["fullScreen"] = nm.canUseFullScreenIntent()
            } catch (_: Exception) {
            }
        }
        try {
            out["lockShow"] = Settings.Secure.getInt(contentResolver, "lock_screen_show_notifications", -1)
        } catch (_: Exception) {
        }
        val ids = ArrayList<Int>()
        try {
            for (n in nm.activeNotifications) ids.add(n.id)
        } catch (_: Exception) {
        }
        out["active"] = ids
        return out
    }

    /** Aviso montado direto pelo Android, sem o plugin, para comparar. */
    private fun postNativeTest(channel: String?): String {
        return try {
            val nm = getSystemService(NotificationManager::class.java)
            var icon = resources.getIdentifier("ic_stat_pill", "drawable", packageName)
            if (icon == 0) icon = applicationInfo.icon
            val b = if (Build.VERSION.SDK_INT >= 26) {
                android.app.Notification.Builder(this, channel ?: "avisos_v2")
            } else {
                @Suppress("DEPRECATION")
                android.app.Notification.Builder(this)
            }
            b.setSmallIcon(icon)
                .setContentTitle("Teste direto do Android")
                .setContentText("Se você vê este aviso, o celular aceita os lembretes do Meu Remédio.")
                .setAutoCancel(true)
            nm.notify(1399999997, b.build())
            "ok"
        } catch (e: Exception) {
            e.toString()
        }
    }

    private fun open(i: Intent, fallback: Intent? = null) {
        try {
            startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            if (fallback != null) startActivity(fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Lembretes de água: canal próprio, separado de tudo dos remédios.
        AguaBridge.registrar(this, flutterEngine)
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
                    "openChannelSettings" -> {
                        val channel = call.arguments as? String
                        val notif = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        if (!channel.isNullOrEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            open(
                                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                    .putExtra(Settings.EXTRA_CHANNEL_ID, channel),
                                notif
                            )
                        } else {
                            open(notif, appDetails())
                        }
                        result.success(true)
                    }
                    "notifDiag" -> result.success(notifDiag())
                    "postNativeTest" -> result.success(postNativeTest(call.arguments as? String))
                    "openDndSettings" -> {
                        open(Intent("android.settings.ZEN_MODE_SETTINGS"), Intent(Settings.ACTION_SETTINGS))
                        result.success(true)
                    }
                    "hasDndAccess" -> {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.isNotificationPolicyAccessGranted)
                    }
                    "openDndAccessSettings" -> {
                        open(
                            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS),
                            Intent("android.settings.ZEN_MODE_SETTINGS")
                        )
                        result.success(true)
                    }
                    "openAutoStart" -> result.success(openAutoStart())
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
                    "playSound" -> {
                        val args = call.arguments as? Map<*, *>
                        val name = args?.get("name") as? String ?: "mr_lembrete"
                        val alarm = args?.get("alarm") as? Boolean ?: true
                        result.success(playSound(name, alarm))
                    }
                    "stopSound" -> {
                        stopSound()
                        result.success(true)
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

package br.com.meuremedio.meu_remedio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * "Proteção dos lembretes": serviço em primeiro plano, discreto, que mantém
 * o Meu Remédio vivo com a tela desligada.
 *
 * Por quê: vários fabricantes (Asus, Xiaomi, Motorola, Samsung…) encerram o
 * app quando a tela apaga e depois IMPEDEM que um app fechado seja acordado
 * pelo próprio alarme ("inicialização automática"). O alarme dispara, mas o
 * receiver nunca roda e o lembrete não aparece. Com um serviço em primeiro
 * plano o processo continua de pé: o alarme é entregue a um app que já está
 * rodando e o fabricante não o mata ao bloquear a tela.
 *
 * Ele não faz nada pesado: não usa CPU nem rede, só existe. A notificação
 * fixa fica no canal de importância mínima (sem som, sem ícone na barra) e
 * mostra a próxima dose.
 */
class GuardianService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!isEnabled(this)) {
            stopSelfSafely()
            return START_NOT_STICKY
        }
        try {
            val n = buildNotification(this)
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIF_ID, n, 0)
            } else {
                startForeground(NOTIF_ID, n)
            }
        } catch (e: Exception) {
            // Android recusou (ex.: início em segundo plano não permitido).
            // Os alarmes continuam armados; só não há a proteção extra.
            Log.w(AlarmEngine.TAG, "proteção não pôde iniciar: $e")
            stopSelfSafely()
            return START_NOT_STICKY
        }
        // Se o sistema matar por falta de memória, volta sozinho.
        return START_STICKY
    }

    /** App tirado da lista de recentes: garante que os alarmes continuam. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        try {
            AlarmEngine.rearmAll(this, "app removido dos recentes")
        } catch (_: Exception) {
        }
    }

    private fun stopSelfSafely() {
        try {
            if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE) else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        stopSelf()
    }

    companion object {
        const val NOTIF_ID = 1400000009
        private const val CHANNEL = "protecao_v1"
        private const val PREFS = "meu_remedio_alarmes"
        private const val KEY_ON = "guardian"

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ON, true)

        fun setEnabled(context: Context, on: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_ON, on).commit()
            if (on) start(context) else stop(context)
        }

        /** Liga (ou atualiza a próxima dose mostrada). Nunca lança. */
        fun start(context: Context) {
            if (!isEnabled(context)) return
            try {
                val i = Intent(context, GuardianService::class.java)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
            } catch (e: Exception) {
                Log.w(AlarmEngine.TAG, "não consegui ligar a proteção: $e")
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, GuardianService::class.java))
            } catch (_: Exception) {
            }
        }

        /** Atualiza só o texto, se o serviço já estiver no ar. */
        fun refresh(context: Context) {
            if (!isEnabled(context)) return
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (nm.activeNotifications.any { it.id == NOTIF_ID }) {
                    nm.notify(NOTIF_ID, buildNotification(context))
                } else {
                    start(context)
                }
            } catch (_: Exception) {
            }
        }

        private fun nextDoseText(context: Context): String {
            val now = System.currentTimeMillis()
            val next = AlarmEngine.loadEntries(context).values
                .filter { it.optInt("id") < AlarmEngine.DOSE_ID_LIMIT }
                .map { it.optLong("at") }
                .filter { it > now }
                .minOrNull() ?: return "Seus lembretes vão tocar mesmo com a tela desligada."
            val cal = Calendar.getInstance().apply { timeInMillis = next }
            val today = Calendar.getInstance()
            val hour = SimpleDateFormat("HH:mm", Locale("pt", "BR")).format(cal.time)
            val sameDay = cal.get(Calendar.YEAR) == today.get(Calendar.YEAR) &&
                cal.get(Calendar.DAY_OF_YEAR) == today.get(Calendar.DAY_OF_YEAR)
            today.add(Calendar.DAY_OF_YEAR, 1)
            val tomorrow = cal.get(Calendar.YEAR) == today.get(Calendar.YEAR) &&
                cal.get(Calendar.DAY_OF_YEAR) == today.get(Calendar.DAY_OF_YEAR)
            val day = when {
                sameDay -> "hoje"
                tomorrow -> "amanhã"
                else -> SimpleDateFormat("dd/MM", Locale("pt", "BR")).format(cal.time)
            }
            return "Próxima dose: $day às $hour"
        }

        fun buildNotification(context: Context): Notification {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
                val ch = NotificationChannel(CHANNEL, "Proteção dos lembretes", NotificationManager.IMPORTANCE_MIN)
                ch.description = "Mantém o app ativo para os lembretes tocarem com a tela desligada. Silencioso."
                ch.setShowBadge(false)
                ch.setSound(null, null)
                ch.enableVibration(false)
                nm.createNotificationChannel(ch)
            }
            var icon = context.resources.getIdentifier("ic_stat_pill", "drawable", context.packageName)
            if (icon == 0) icon = context.applicationInfo.icon
            val open = Intent().apply {
                setClassName(context.packageName, "br.com.meuremedio.meu_remedio.MainActivity")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pi = PendingIntent.getActivity(
                context, NOTIF_ID, open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).setPriority(Notification.PRIORITY_MIN)
            }
            b.setSmallIcon(icon)
                .setContentTitle("Lembretes protegidos")
                .setContentText(nextDoseText(context))
                .setContentIntent(pi)
                .setOngoing(true)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_SERVICE)
            if (Build.VERSION.SDK_INT >= 31) {
                b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return b.build()
        }
    }
}

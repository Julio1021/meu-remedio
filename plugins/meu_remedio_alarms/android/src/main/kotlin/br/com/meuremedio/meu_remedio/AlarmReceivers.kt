package br.com.meuremedio.meu_remedio

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log
import org.json.JSONObject

/** Disparo de um lembrete: posta a notificação direto, sem acordar o Flutter. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val raw = intent.getStringExtra("entry") ?: return
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MeuRemedio:alarme")
        try {
            wakeLock.acquire(15_000)
            AlarmEngine.deliver(context, JSONObject(raw))
            // Se o celular tinha derrubado a proteção, ela volta aqui (o
            // Android permite iniciar o serviço a partir de um despertador).
            GuardianService.start(context)
        } catch (e: Exception) {
            Log.e(AlarmEngine.TAG, "falha ao entregar lembrete: $e")
        } finally {
            if (wakeLock.isHeld) wakeLock.release()
        }
    }
}

/**
 * Rearma os lembretes quando o sistema apaga ou desloca os alarmes:
 * aparelho ligado, app atualizado, relógio ou fuso mudados, permissão de
 * alarme exato liberada.
 */
class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        Log.i(AlarmEngine.TAG, "rearmando lembretes: $action")
        when (action) {
            Intent.ACTION_TIMEZONE_CHANGED ->
                AlarmEngine.rearmAll(context, "fuso mudou", recomputeWall = true)
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED ->
                AlarmEngine.rearmAll(context, "permissão de alarme exato mudou")
            else -> AlarmEngine.rearmAll(context, action)
        }
        GuardianService.start(context)
    }
}

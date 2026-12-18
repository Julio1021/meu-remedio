package br.com.meuremedio.meu_remedio

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Motor nativo de lembretes.
 *
 * Antes, cada lembrete dependia só do receiver do plugin de notificações:
 * o alarme era do tipo despertador, mas com o "showIntent" apontando para
 * um broadcast (não para a tela do alarme) e sem nenhuma segunda chance se
 * o fabricante segurasse a entrega com o app fechado — o aviso chegava
 * minutos depois, ou não chegava.
 *
 * Agora o caminho principal é este: o plano inteiro fica gravado aqui,
 * cada dose é armada com setAlarmClock (showIntent = tela do app) para um
 * receiver próprio que monta e posta a notificação direto no Android, sem
 * depender de Dart/Flutter acordarem. O Dart mantém, para as próximas 48 h,
 * uma reserva pelo plugin 60 s depois; quando este motor entrega no
 * horário, ele cancela a reserva — e se este caminho for segurado pelo
 * celular, a reserva entrega com no máximo 1 minuto de atraso, sem
 * duplicar (marcadores de "já entregue"/"cancelado" e conferência dos
 * avisos ativos).
 *
 * Ao ligar o aparelho, atualizar o app, mudar o relógio/fuso ou liberar a
 * permissão de alarme exato, tudo que está gravado é rearmado.
 */
object AlarmEngine {
    const val TAG = "MeuRemedioAlarme"
    const val ACTION_FIRE = "br.com.meuremedio.meu_remedio.ALARME"

    /** IDs de dose ficam abaixo disto; teste/resumo/avisos ficam acima. */
    const val DOSE_ID_LIMIT = 1399999998

    private const val PREFS = "meu_remedio_alarmes"
    private const val KEY_ENTRIES = "entries"
    private const val KEY_FIRED = "fired"
    private const val KEY_CANCELLED = "cancelled"

    // ---------------------------------------------------------------- store
    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    fun loadEntries(context: Context): LinkedHashMap<Int, JSONObject> {
        val out = LinkedHashMap<Int, JSONObject>()
        try {
            val raw = prefs(context).getString(KEY_ENTRIES, null) ?: return out
            val obj = JSONObject(raw)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val id = k.toIntOrNull() ?: continue
                out[id] = obj.getJSONObject(k)
            }
        } catch (e: Exception) {
            Log.e(TAG, "falha ao ler lembretes gravados: $e")
        }
        return out
    }

    @Synchronized
    private fun saveEntries(context: Context, entries: Map<Int, JSONObject>) {
        val obj = JSONObject()
        for ((id, e) in entries) obj.put(id.toString(), e)
        prefs(context).edit().putString(KEY_ENTRIES, obj.toString()).commit()
    }

    @Synchronized
    private fun markers(context: Context, key: String): JSONObject {
        return try {
            JSONObject(prefs(context).getString(key, null) ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
    }

    @Synchronized
    private fun saveMarkers(context: Context, key: String, obj: JSONObject) {
        // Poda: marcadores com mais de 14 dias não servem mais.
        val limit = System.currentTimeMillis() - 14L * 24 * 3600 * 1000
        val keys = ArrayList<String>()
        val it = obj.keys()
        while (it.hasNext()) keys.add(it.next())
        for (k in keys) if (obj.optLong(k, 0) < limit) obj.remove(k)
        prefs(context).edit().putString(key, obj.toString()).commit()
    }

    private fun firedKey(entry: JSONObject) = "${entry.optInt("id")}@${entry.optLong("at")}"

    // ------------------------------------------------------------- intents
    private fun fireIntent(context: Context, entry: JSONObject): Intent {
        val id = entry.optInt("id")
        return Intent(context, AlarmReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse("meuremedio://alarme/$id")
            putExtra("entry", entry.toString())
        }
    }

    private fun firePendingIntent(context: Context, entry: JSONObject): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(context, entry.optInt("id"), fireIntent(context, entry), flags)
    }

    /** Toque no aviso (e tela cheia): mesmo intent que o plugin montava. */
    private fun contentPendingIntent(context: Context, entry: JSONObject): PendingIntent {
        val intent = Intent().apply {
            setClassName(context.packageName, "br.com.meuremedio.meu_remedio.MainActivity")
            action = "SELECT_NOTIFICATION"
            putExtra("notificationId", entry.optInt("id"))
            if (entry.has("payload") && !entry.isNull("payload")) {
                putExtra("payload", entry.optString("payload"))
            }
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getActivity(context, entry.optInt("id"), intent, flags)
    }

    // -------------------------------------------------------------- armar
    fun canExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return try {
            am.canScheduleExactAlarms()
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Arma um lembrete. Dose = despertador (setAlarmClock, o sistema não
     * adia nem em soneca/economia); aviso comum = exato permitindo soneca.
     * Sem permissão de alarme exato, cai para o modo que o Android aceita
     * (pode atrasar) em vez de perder o lembrete.
     * Devolve true se armou no modo exato/despertador.
     */
    fun arm(context: Context, entry: JSONObject): Boolean {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = entry.optLong("at")
        val pi = firePendingIntent(context, entry)
        val exact = canExact(context)
        return try {
            when {
                exact && entry.optBoolean("alarmClock", true) -> {
                    val show = contentPendingIntent(context, entry)
                    am.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pi)
                    true
                }
                exact -> {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    true
                }
                else -> {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    false
                }
            }
        } catch (e: SecurityException) {
            Log.w(TAG, "alarme exato recusado (${entry.optInt("id")}): $e")
            try {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            } catch (e2: Exception) {
                Log.e(TAG, "falha ao armar lembrete ${entry.optInt("id")}: $e2")
            }
            false
        } catch (e: Exception) {
            Log.e(TAG, "falha ao armar lembrete ${entry.optInt("id")}: $e")
            false
        }
    }

    private fun disarm(context: Context, id: Int) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse("meuremedio://alarme/$id")
        }
        val pi = PendingIntent.getBroadcast(
            context, id, intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    /**
     * Cancela a reserva do plugin para este id (alarme + cache dele), para
     * o aviso não tocar duas vezes quando este motor já entregou.
     */
    fun cancelPluginBackup(context: Context, id: Int) {
        try {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent().setClassName(
                context.packageName,
                "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"
            )
            val pi = PendingIntent.getBroadcast(
                context, id, intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                am.cancel(pi)
                pi.cancel()
            }
        } catch (e: Exception) {
            Log.w(TAG, "não consegui cancelar a reserva do plugin ($id): $e")
        }
        try {
            val sp = context.getSharedPreferences("scheduled_notifications", Context.MODE_PRIVATE)
            val raw = sp.getString("scheduled_notifications", null) ?: return
            val arr = JSONArray(raw)
            val kept = JSONArray()
            var changed = false
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i)
                if (item != null && item.optInt("id", -1) == id) {
                    changed = true
                } else if (item != null) {
                    kept.put(item)
                }
            }
            if (changed) sp.edit().putString("scheduled_notifications", kept.toString()).apply()
        } catch (e: Exception) {
            Log.w(TAG, "não consegui limpar a reserva do cache do plugin ($id): $e")
        }
    }

    // ------------------------------------------------- operações do Dart
    /**
     * Sincroniza o plano de doses: grava o plano, rearma as próximas 72 h
     * (conserta alarme que o celular tenha derrubado) e o que mudou, e
     * cancela os de dose que saíram do plano. Teste, resumo e
     * avisos (ids acima do limite) não são tocados aqui.
     */
    /** Dois lembretes são o mesmo se tudo que importa é igual (armedAt não conta). */
    private fun sameEntry(a: JSONObject, b: JSONObject): Boolean {
        val longs = listOf("at", "timeoutMs")
        val strings = listOf("title", "body", "payload", "channelId", "category", "soundName")
        val bools = listOf("fullScreen", "ongoing", "autoCancel", "insistent", "alarmClock", "playSound", "vibration")
        for (k in longs) if (a.optLong(k, -1) != b.optLong(k, -1)) return false
        for (k in strings) if (a.optString(k) != b.optString(k)) return false
        for (k in bools) if (a.optBoolean(k) != b.optBoolean(k)) return false
        if (a.optInt("color", 0) != b.optInt("color", 0)) return false
        val aa = a.optJSONArray("actions")?.toString() ?: ""
        val ba = b.optJSONArray("actions")?.toString() ?: ""
        return aa == ba
    }

    @Synchronized
    fun syncDoses(context: Context, planned: List<JSONObject>): Map<String, Any?> {
        val started = System.currentTimeMillis()
        val entries = loadEntries(context)
        val planIds = HashSet<Int>()
        // Rearma sempre as próximas 72 h (conserta alarme derrubado pelo
        // celular); além disso, só o que é novo ou mudou — rearmar centenas
        // de alarmes a cada volta ao app pesaria sem ganho.
        val rearmUntil = started + 72L * 3600 * 1000
        val toArm = ArrayList<JSONObject>()
        for (e in planned) {
            val id = e.optInt("id")
            planIds.add(id)
            val stored = entries[id]
            if (stored == null || e.optLong("at") <= rearmUntil || !sameEntry(stored, e)) {
                entries[id] = e
                toArm.add(e)
            }
        }
        val obsolete = entries.keys.filter { it < DOSE_ID_LIMIT && it !in planIds }
        for (id in obsolete) {
            disarm(context, id)
            entries.remove(id)
        }
        saveEntries(context, entries)
        clearCancelled(context, planIds)
        var exact = true
        for (e in toArm) {
            if (!arm(context, e)) exact = false
        }
        Log.i(
            TAG,
            "plano sincronizado: ${planned.size} lembretes (${toArm.size} rearmados), " +
                "${obsolete.size} cancelados, exato=$exact, ${System.currentTimeMillis() - started}ms"
        )
        GuardianService.refresh(context)
        return mapOf("armed" to planned.size, "exact" to exact)
    }

    /** Agenda um lembrete avulso (teste, adiamento, resumo, avisos). */
    @Synchronized
    fun scheduleOne(context: Context, entry: JSONObject): Map<String, Any?> {
        val entries = loadEntries(context)
        entries[entry.optInt("id")] = entry
        saveEntries(context, entries)
        clearCancelled(context, setOf(entry.optInt("id")))
        val exact = arm(context, entry)
        return mapOf("armed" to 1, "exact" to exact)
    }

    /**
     * Cancela lembretes (ex.: dose tomada). Grava marcador para uma entrega
     * atrasada que já esteja na fila do celular não ressuscitar o aviso.
     */
    @Synchronized
    fun cancel(context: Context, ids: List<Int>) {
        val entries = loadEntries(context)
        val cancelled = markers(context, KEY_CANCELLED)
        val now = System.currentTimeMillis()
        for (id in ids) {
            disarm(context, id)
            cancelPluginBackup(context, id)
            entries.remove(id)
            cancelled.put(id.toString(), now)
        }
        saveEntries(context, entries)
        saveMarkers(context, KEY_CANCELLED, cancelled)
    }

    @Synchronized
    fun cancelAll(context: Context) {
        val entries = loadEntries(context)
        for (id in entries.keys) disarm(context, id)
        prefs(context).edit()
            .remove(KEY_ENTRIES).remove(KEY_FIRED).remove(KEY_CANCELLED)
            .commit()
    }

    private fun clearCancelled(context: Context, ids: Set<Int>) {
        val cancelled = markers(context, KEY_CANCELLED)
        var changed = false
        for (id in ids) {
            if (cancelled.has(id.toString())) {
                cancelled.remove(id.toString())
                changed = true
            }
        }
        if (changed) saveMarkers(context, KEY_CANCELLED, cancelled)
    }

    // ------------------------------------------------- investigação
    private const val KEY_WIPED_AT = "wipedAt"
    private const val KEY_WIPED_COUNT = "wipedCount"

    /** Se o Android ainda tem o alarme deste id (o "forçar parada" apaga todos). */
    private fun isArmed(context: Context, id: Int): Boolean {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse("meuremedio://alarme/$id")
        }
        return PendingIntent.getBroadcast(
            context, id, intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        ) != null
    }

    /**
     * Confere, ao abrir o app (antes de rearmar), se os alarmes gravados
     * ainda existem no Android. Quando o celular encerra o app "à força"
     * (forçar parada, limpeza do fabricante ao fechar/limpar recentes), o
     * Android apaga todos os alarmes do app — e nenhum lembrete toca até
     * o app ser aberto de novo. Registra o ocorrido e devolve quantos sumiram.
     */
    @Synchronized
    fun checkWiped(context: Context): Int {
        val now = System.currentTimeMillis()
        val future = loadEntries(context).filter { it.value.optLong("at") > now + 5_000 }
        if (future.isEmpty()) return 0
        val lost = future.keys.count { !isArmed(context, it) }
        // Logo depois de uma atualização do app, o Android pode ainda não ter
        // rearmado: conserta, mas não acusa o celular.
        val justUpdated = try {
            now - context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime < 10 * 60_000L
        } catch (_: Exception) {
            false
        }
        if (lost > 0 && justUpdated) {
            rearmAll(context, "app recém-atualizado")
            return 0
        }
        if (lost > 0) {
            prefs(context).edit()
                .putLong(KEY_WIPED_AT, now)
                .putInt(KEY_WIPED_COUNT, lost)
                .commit()
            Log.w(TAG, "lembretes apagados pelo sistema: $lost de ${future.size} (app encerrado à força?)")
            // Volta tudo já, sem esperar o Dart.
            rearmAll(context, "lembretes apagados pelo sistema")
        } else {
            Log.i(TAG, "conferência: ${future.size} lembretes continuam armados")
        }
        return lost
    }

    fun clearWiped(context: Context) {
        prefs(context).edit().remove(KEY_WIPED_AT).remove(KEY_WIPED_COUNT).commit()
    }

    /** Últimos encerramentos do app, como o Android registrou (Android 11+). */
    fun exitHistory(context: Context): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < 30) return emptyList()
        return try {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
            am.getHistoricalProcessExitReasons(context.packageName, 0, 8)
                .filter { it.processName == context.packageName }
                .map {
                    mapOf(
                        "reason" to it.reason,
                        "description" to (it.description ?: ""),
                        "at" to it.timestamp,
                        "importance" to it.importance
                    )
                }
        } catch (e: Exception) {
            Log.w(TAG, "sem histórico de encerramento: $e")
            emptyList()
        }
    }

    fun health(context: Context): Map<String, Any?> {
        val p = prefs(context)
        return mapOf(
            "wipedAt" to p.getLong(KEY_WIPED_AT, 0L),
            "wipedCount" to p.getInt(KEY_WIPED_COUNT, 0),
            "exits" to exitHistory(context),
            "guardian" to GuardianService.isEnabled(context)
        )
    }

    fun diag(context: Context): Map<String, Any?> {
        val entries = loadEntries(context)
        val now = System.currentTimeMillis()
        val next = entries.values.map { it.optLong("at") }.filter { it > now }.minOrNull()
        return mapOf(
            "guardian" to GuardianService.isEnabled(context),
            "stored" to entries.size,
            "nextAt" to (next ?: 0L),
            "exact" to canExact(context)
        )
    }

    // ---------------------------------------------------------- entrega
    /**
     * Entrega um lembrete que disparou. Devolve true se postou.
     * Não posta de novo se a reserva do plugin já entregou (aviso ativo),
     * se já foi entregue ou se foi cancelado depois de armado.
     */
    @Synchronized
    fun deliver(context: Context, entry: JSONObject): Boolean {
        val id = entry.optInt("id")
        val at = entry.optLong("at")
        val delay = System.currentTimeMillis() - at

        val cancelled = markers(context, KEY_CANCELLED)
        val cancelledAt = cancelled.optLong(id.toString(), 0)
        if (cancelledAt > 0 && cancelledAt >= entry.optLong("armedAt", 0)) {
            Log.i(TAG, "lembrete $id ignorado: cancelado antes de entregar (atraso ${delay}ms)")
            removeEntry(context, id)
            return false
        }
        val fired = markers(context, KEY_FIRED)
        if (fired.has(firedKey(entry))) {
            Log.i(TAG, "lembrete $id ignorado: já entregue (atraso ${delay}ms)")
            removeEntry(context, id)
            return false
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        try {
            if (nm.activeNotifications.any { it.id == id }) {
                Log.i(TAG, "lembrete $id já estava na tela (reserva entregou antes; atraso ${delay}ms)")
                fired.put(firedKey(entry), System.currentTimeMillis())
                saveMarkers(context, KEY_FIRED, fired)
                finishEntry(context, entry)
                cancelPluginBackup(context, id)
                return false
            }
        } catch (_: Exception) {
        }

        val posted = post(context, entry)
        Log.i(TAG, "lembrete $id entregue: postou=$posted atraso=${delay}ms")
        if (posted) {
            fired.put(firedKey(entry), System.currentTimeMillis())
            saveMarkers(context, KEY_FIRED, fired)
        }
        finishEntry(context, entry)
        cancelPluginBackup(context, id)
        return posted
    }

    /** Próxima ocorrência de um lembrete diário (resumo), a partir de hoje. */
    private fun rollDaily(entry: JSONObject): JSONObject {
        val next = JSONObject(entry.toString())
        val wall = wallOf(next)
        val cal = Calendar.getInstance()
        cal.set(wall[0], wall[1] - 1, wall[2], wall[3], wall[4], wall[5])
        cal.set(Calendar.MILLISECOND, 0)
        while (cal.timeInMillis <= System.currentTimeMillis()) {
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        next.put("at", cal.timeInMillis)
        next.put(
            "wall",
            JSONArray(
                listOf(
                    cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1,
                    cal.get(Calendar.DAY_OF_MONTH), cal.get(Calendar.HOUR_OF_DAY),
                    cal.get(Calendar.MINUTE), cal.get(Calendar.SECOND)
                )
            )
        )
        next.put("armedAt", System.currentTimeMillis())
        return next
    }

    /** Tira o lembrete do plano; resumo diário rola para o dia seguinte. */
    private fun finishEntry(context: Context, entry: JSONObject) {
        if (entry.optBoolean("repeatDaily", false)) {
            val next = rollDaily(entry)
            val entries = loadEntries(context)
            entries[next.optInt("id")] = next
            saveEntries(context, entries)
            arm(context, next)
        } else {
            removeEntry(context, entry.optInt("id"))
        }
    }

    private fun removeEntry(context: Context, id: Int) {
        val entries = loadEntries(context)
        if (entries.remove(id) != null) saveEntries(context, entries)
    }

    private fun wallOf(entry: JSONObject): IntArray {
        val w = entry.optJSONArray("wall")
        if (w != null && w.length() >= 6) {
            return IntArray(6) { w.optInt(it) }
        }
        val cal = Calendar.getInstance()
        cal.timeInMillis = entry.optLong("at")
        return intArrayOf(
            cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH), cal.get(Calendar.HOUR_OF_DAY),
            cal.get(Calendar.MINUTE), cal.get(Calendar.SECOND)
        )
    }

    /**
     * Rearma tudo que está gravado (ligar o aparelho, atualizar o app,
     * relógio/fuso/permissão mudaram). Lembrete vencido enquanto o celular
     * estava desligado é entregue na hora, como já acontecia; o resumo
     * diário rola para o próximo dia. Com [recomputeWall], o horário de
     * parede é recalculado no fuso novo (08:00 continua 08:00).
     */
    @Synchronized
    fun rearmAll(context: Context, reason: String, recomputeWall: Boolean = false) {
        val entries = loadEntries(context)
        if (entries.isEmpty()) return
        val now = System.currentTimeMillis()
        val overdue = ArrayList<JSONObject>()
        var rearmed = 0
        for ((id, e) in entries) {
            if (recomputeWall) {
                val wall = wallOf(e)
                val cal = Calendar.getInstance()
                cal.set(wall[0], wall[1] - 1, wall[2], wall[3], wall[4], wall[5])
                cal.set(Calendar.MILLISECOND, 0)
                e.put("at", cal.timeInMillis)
            }
            when {
                e.optLong("at") > now -> {
                    e.put("armedAt", now)
                    arm(context, e)
                    rearmed++
                }
                e.optBoolean("repeatDaily", false) -> {
                    val next = rollDaily(e)
                    entries[id] = next
                    arm(context, next)
                    rearmed++
                }
                else -> overdue.add(e)
            }
        }
        saveEntries(context, entries)
        Log.i(TAG, "rearmados $rearmed lembretes ($reason); vencidos: ${overdue.size}")
        for (e in overdue.sortedBy { it.optLong("at") }) {
            cancelPluginBackup(context, e.optInt("id"))
            deliver(context, e)
        }
    }

    // ----------------------------------------------------- notificação
    private fun ensureChannel(context: Context, entry: JSONObject) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = entry.optString("channelId")
        if (channelId.isEmpty() || nm.getNotificationChannel(channelId) != null) return
        val channel = NotificationChannel(
            channelId,
            entry.optString("channelName", "Lembretes"),
            entry.optInt("importance", NotificationManager.IMPORTANCE_HIGH)
        )
        val desc = entry.optString("channelDesc")
        if (desc.isNotEmpty()) channel.description = desc
        val usage = entry.optInt("audioUsage", AudioAttributes.USAGE_NOTIFICATION)
        val attrs = AudioAttributes.Builder()
            .setUsage(usage)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (!entry.optBoolean("playSound", true)) {
            channel.setSound(null, null)
        } else {
            val soundName = entry.optString("soundName")
            val uri = if (soundName.isNotEmpty()) {
                Uri.parse("android.resource://${context.packageName}/raw/$soundName")
            } else if (usage == AudioAttributes.USAGE_ALARM) {
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            } else {
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            }
            channel.setSound(uri, attrs)
        }
        channel.enableVibration(entry.optBoolean("vibration", true))
        val pattern = entry.optJSONArray("vibrationPattern")
        if (pattern != null && pattern.length() > 0) {
            channel.vibrationPattern = LongArray(pattern.length()) { pattern.optLong(it) }
        }
        channel.lockscreenVisibility = entry.optInt("visibility", Notification.VISIBILITY_PUBLIC)
        try {
            nm.createNotificationChannel(channel)
        } catch (e: Exception) {
            Log.w(TAG, "falha ao criar canal $channelId: $e")
        }
    }

    /** Monta e posta a notificação, igual à que o plugin montava. */
    fun post(context: Context, entry: JSONObject): Boolean {
        return try {
            ensureChannel(context, entry)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            var icon = context.resources.getIdentifier("ic_stat_pill", "drawable", context.packageName)
            if (icon == 0) icon = context.applicationInfo.icon

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, entry.optString("channelId"))
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val body = entry.optString("body")
            builder.setSmallIcon(icon)
                .setContentTitle(entry.optString("title"))
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setTicker(entry.optString("ticker").ifEmpty { null })
                .setContentIntent(contentPendingIntent(context, entry))
                .setAutoCancel(entry.optBoolean("autoCancel", true))
                .setOngoing(entry.optBoolean("ongoing", false))
                .setOnlyAlertOnce(true)
                .setShowWhen(true)
                .setWhen(entry.optLong("at"))
                .setPriority(entry.optInt("priority", Notification.PRIORITY_HIGH))
                .setVisibility(entry.optInt("visibility", Notification.VISIBILITY_PUBLIC))
            if (entry.has("color") && !entry.isNull("color")) builder.setColor(entry.optInt("color"))
            val category = entry.optString("category")
            if (category.isNotEmpty()) builder.setCategory(category)
            if (entry.optBoolean("fullScreen", false)) {
                builder.setFullScreenIntent(contentPendingIntent(context, entry), true)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && entry.has("timeoutMs") && !entry.isNull("timeoutMs")) {
                val timeout = entry.optLong("timeoutMs", 0)
                if (timeout > 0) builder.setTimeoutAfter(timeout)
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                // Sem canais (Android 7-): som e vibração vão na notificação.
                if (entry.optBoolean("playSound", true)) {
                    val soundName = entry.optString("soundName")
                    val uri = if (soundName.isNotEmpty()) {
                        Uri.parse("android.resource://${context.packageName}/raw/$soundName")
                    } else if (entry.optInt("audioUsage") == AudioAttributes.USAGE_ALARM) {
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    } else {
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    }
                    builder.setSound(uri)
                }
                if (entry.optBoolean("vibration", true)) {
                    val pattern = entry.optJSONArray("vibrationPattern")
                    if (pattern != null && pattern.length() > 0) {
                        builder.setVibrate(LongArray(pattern.length()) { pattern.optLong(it) })
                    } else {
                        builder.setDefaults(Notification.DEFAULT_VIBRATE)
                    }
                }
            }
            val actions = entry.optJSONArray("actions")
            if (actions != null) {
                var requestCode = entry.optInt("id") * 16
                for (i in 0 until actions.length()) {
                    val a = actions.optJSONObject(i) ?: continue
                    val actionIntent = Intent().apply {
                        setClassName(
                            context.packageName,
                            "com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"
                        )
                        action = "com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver.ACTION_TAPPED"
                        putExtra("notificationId", entry.optInt("id"))
                        putExtra("actionId", a.optString("id"))
                        putExtra("cancelNotification", true)
                        if (entry.has("payload") && !entry.isNull("payload")) {
                            putExtra("payload", entry.optString("payload"))
                        }
                    }
                    val pi = PendingIntent.getBroadcast(
                        context, requestCode++, actionIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    @Suppress("DEPRECATION")
                    builder.addAction(
                        Notification.Action.Builder(0, a.optString("title"), pi).build()
                    )
                }
            }
            val notification = builder.build()
            if (entry.optBoolean("insistent", false)) {
                notification.flags = notification.flags or Notification.FLAG_INSISTENT
            }
            nm.notify(entry.optInt("id"), notification)
            true
        } catch (e: Exception) {
            Log.e(TAG, "falha ao postar lembrete ${entry.optInt("id")}: $e")
            false
        }
    }
}

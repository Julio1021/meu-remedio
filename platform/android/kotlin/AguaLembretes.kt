package br.com.meuremedio.meu_remedio

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Lembretes de água — totalmente separados dos lembretes de remédio.
 *
 * * canal próprio ([CANAL]), id de notificação próprio ([NOTIF_ID]) e um único
 *   alarme próprio (PendingIntent deste receiver), em faixa que nunca colide
 *   com os ids das doses (0..~134 milhões, 1,39–1,5 bilhão);
 * * nada aqui chama cancelAll nem toca nos canais, alarmes ou notificações
 *   dos remédios;
 * * só um alarme de água fica armado por vez (o próximo); ao disparar, ele
 *   mostra o lembrete com o progresso real do dia e arma o seguinte;
 * * os botões da notificação ("+250 ml", "+500 ml", "Depois") registram sem
 *   abrir o app: o gole fica numa fila que o app grava ao abrir.
 */
object Agua {
    const val CANAL = "agua_lembretes_v1"
    const val NOTIF_ID = 1700000001
    private const val REQ_ALARME = 1700001
    private const val REQ_ABRIR = 1700002
    private const val REQ_ADD1 = 1700003
    private const val REQ_ADD2 = 1700004
    private const val REQ_DEPOIS = 1700005

    const val ACAO_DISPARO = "br.com.meuremedio.agua.DISPARO"
    const val ACAO_ADD = "br.com.meuremedio.agua.ADD"
    const val ACAO_DEPOIS = "br.com.meuremedio.agua.DEPOIS"
    const val ACAO_ABRIR = "br.com.meuremedio.agua.ABRIR"

    private const val ADIAR_MIN = 30

    fun prefs(ctx: Context): SharedPreferences = ctx.getSharedPreferences("mr_agua", Context.MODE_PRIVATE)

    private val fmtDia = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    fun dia(ms: Long): String = synchronized(fmtDia) { fmtDia.format(Date(ms)) }

    // ------------------------------------------------------------ estado

    data class Estado(
        val on: Boolean,
        val meta: Int,
        val copo: Int,
        val ini: Int,
        val fim: Int,
        val intervalo: Int,
        val total: Int,
        val ultimo: Long,
        val seq: Int,
        val adiar: Long,
    ) {
        val falta: Int get() = max(0, meta - total)
        val frac: Float get() = if (meta <= 0) 0f else min(1f, total.toFloat() / meta)
        val bateu: Boolean get() = meta > 0 && total >= meta
    }

    private fun pendentes(p: SharedPreferences): JSONArray =
        try { JSONArray(p.getString("pend", "[]") ?: "[]") } catch (_: Exception) { JSONArray() }

    fun estado(ctx: Context, agora: Long = System.currentTimeMillis()): Estado {
        val p = prefs(ctx)
        val hoje = dia(agora)
        val ontem = dia(Calendar.getInstance().apply { timeInMillis = agora; add(Calendar.DAY_OF_YEAR, -1) }.timeInMillis)
        val diaApp = p.getString("dia", "") ?: ""
        val metaDia = p.getInt("meta", 2000)
        var total = if (diaApp == hoje) p.getInt("base", 0) else 0
        // "seq" vem do app: dias seguidos com a meta batida antes do dia que ele enviou.
        val seq = when (diaApp) {
            hoje -> p.getInt("seq", 0)
            ontem -> if (metaDia > 0 && p.getInt("base", 0) >= metaDia) p.getInt("seq", 0) + 1 else 0
            else -> 0
        }
        var ultimo = p.getLong("ultimo", 0L)
        val pend = pendentes(p)
        for (i in 0 until pend.length()) {
            val e = pend.optJSONArray(i) ?: continue
            val ts = e.optLong(0)
            if (dia(ts) == hoje) total += e.optInt(1)
            ultimo = max(ultimo, ts)
        }
        return Estado(
            on = p.getBoolean("on", false),
            meta = metaDia,
            copo = p.getInt("copo", 250),
            ini = p.getInt("ini", 8 * 60),
            fim = p.getInt("fim", 22 * 60),
            intervalo = max(15, p.getInt("intervalo", 60)),
            total = total,
            ultimo = ultimo,
            seq = seq,
            adiar = p.getLong("adiar", 0L),
        )
    }

    /** Sequência mostrada: dias anteriores seguidos + hoje, se já bateu. */
    fun sequencia(e: Estado) = e.seq + if (e.bateu) 1 else 0

    // ------------------------------------------------------------ agenda

    private fun emMinutos(cal: Calendar, minutos: Int): Long {
        val c = cal.clone() as Calendar
        c.set(Calendar.HOUR_OF_DAY, minutos / 60)
        c.set(Calendar.MINUTE, minutos % 60)
        c.set(Calendar.SECOND, 0)
        c.set(Calendar.MILLISECOND, 0)
        return c.timeInMillis
    }

    /**
     * Próximo lembrete: o próximo horário da grade (início + n × intervalo,
     * até o fim), nunca antes de um intervalo depois do último copo; com a
     * meta do dia batida, só no dia seguinte.
     */
    fun proximo(e: Estado, agora: Long): Long? {
        if (!e.on || e.meta <= 0) return null
        if (e.adiar > agora) return e.adiar
        val base = Calendar.getInstance().apply { timeInMillis = agora }
        for (d in 0..2) {
            val cal = (base.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, d) }
            if (d == 0 && e.bateu) continue
            val ini = emMinutos(cal, e.ini)
            val fim = emMinutos(cal, max(e.ini, e.fim))
            var t = ini
            while (t <= fim) {
                if (t > agora + 20_000) {
                    var cand = t
                    if (dia(e.ultimo) == dia(cand)) cand = max(cand, e.ultimo + e.intervalo * 60_000L)
                    if (cand <= fim) return cand
                    break
                }
                t += e.intervalo * 60_000L
            }
        }
        return null
    }

    private fun alarmIntent(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQ_ALARME,
        Intent(ctx, AguaAlarmReceiver::class.java).setAction(ACAO_DISPARO),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Arma (ou desarma) o único alarme de água. Devolve o horário armado. */
    fun armar(ctx: Context, agora: Long = System.currentTimeMillis()): Long? {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = alarmIntent(ctx)
        val t = proximo(estado(ctx, agora), agora)
        if (t == null) {
            am.cancel(pi)
            prefs(ctx).edit().putLong("armado", 0L).apply()
            return null
        }
        try {
            val exato = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
            if (exato && Build.VERSION.SDK_INT >= 23) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
            } else if (Build.VERSION.SDK_INT >= 23) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, t, pi)
            }
        } catch (_: Exception) {
            try { am.set(AlarmManager.RTC_WAKEUP, t, pi) } catch (_: Exception) {}
        }
        prefs(ctx).edit().putLong("armado", t).apply()
        return t
    }

    // ------------------------------------------------------------ frases

    private val chamadas = listOf(
        "Hora de um gole d'água 💧",
        "Seu corpo pediu água 💦",
        "Pausa rápida: um copo d'água?",
        "Bora hidratar? 🥤",
        "Um copinho agora faz bem 💧",
        "Água à vista! 🌊",
        "Que tal uma pausa para a água?",
        "Gole de energia: água! ⚡",
        "Lembrete amigo: beba água 🙂",
        "Seu cérebro agradece um copo 🧠",
    )
    private val quasePronto = listOf(
        "Falta pouco para a meta! 🎯",
        "Reta final da meta de hoje 🏁",
        "Quase lá! Mais um copo 💪",
    )
    private val inicio = listOf(
        "Comece o dia com água 🌅",
        "Primeiro copo do dia? ☀️",
        "Acorde o corpo: um copo d'água 💧",
    )
    private val curiosidades = listOf(
        "Até 2% a menos de água no corpo já tira a concentração.",
        "Água ajuda os remédios a agir e a proteger o estômago.",
        "Cansaço e dor de cabeça no meio da tarde podem ser sede.",
        "Beber aos poucos o dia todo hidrata melhor que tudo de uma vez.",
        "Seu corpo é cerca de 60% água. Vamos manter assim!",
        "A sede chega quando você já está começando a desidratar.",
        "Pele, rins e intestino funcionam melhor bem hidratados.",
        "Uma garrafinha por perto dobra as chances de bater a meta.",
    )
    private val vivas = listOf(
        "Boa! 💦", "Isso aí! 💧", "Mandou bem! 🙌", "Hidratado! ✨", "Show! 🥤", "Arrasou! 💪",
    )

    private fun gira(ctx: Context, chave: String, lista: List<String>): String {
        val p = prefs(ctx)
        val n = p.getInt(chave, (System.currentTimeMillis() / 1000).toInt() and 0xFF)
        p.edit().putInt(chave, n + 1).apply()
        return lista[Math.floorMod(n, lista.size)]
    }

    private fun ml(v: Int): String {
        return if (v >= 1000) String.format(Locale("pt", "BR"), "%,d", v).replace(',', '.') + " ml" else "$v ml"
    }

    private fun linhaProgresso(e: Estado) =
        if (e.bateu) "${ml(e.total)} de ${ml(e.meta)} • meta batida!"
        else "${ml(e.total)} de ${ml(e.meta)} • faltam ${ml(e.falta)}"

    private fun linhaSequencia(e: Estado): String {
        val s = sequencia(e)
        return when {
            s >= 2 -> "🔥 $s dias seguidos batendo a meta"
            e.seq == 1 -> "🔥 Ontem você bateu a meta. Bora repetir?"
            else -> "Bata a meta hoje e comece uma sequência 🔥"
        }
    }

    // ------------------------------------------------------------ desenho

    /** Copo desenhado com o nível de água do dia (o ícone grande da notificação). */
    fun copo(frac: Float, fase: Float = 0f, festa: Boolean = false, px: Int = 192): Bitmap {
        val s = 192
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        if (px != s) c.scale(px / s.toFloat(), px / s.toFloat())
        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        p.color = if (festa) Color.parseColor("#C6FF3D") else Color.parseColor("#EEF8D3")
        c.drawCircle(s / 2f, s / 2f, s / 2f, p)

        val vidro = Path().apply {
            moveTo(54f, 38f)
            lineTo(138f, 38f)
            lineTo(126f, 156f)
            quadTo(125f, 164f, 116f, 164f)
            lineTo(76f, 164f)
            quadTo(67f, 164f, 66f, 156f)
            close()
        }
        p.color = Color.WHITE
        p.style = Paint.Style.FILL
        c.drawPath(vidro, p)

        val f = frac.coerceIn(0f, 1f)
        if (f > 0f) {
            c.save()
            c.clipPath(vidro)
            val topo = 164f - (164f - 46f) * f
            val onda = Path()
            onda.moveTo(40f, 200f)
            onda.lineTo(40f, topo)
            var x = 40f
            while (x <= 152f) {
                val y = topo + 5f * sin(((x / 26f) + fase) * PI.toFloat())
                onda.lineTo(x, y)
                x += 4f
            }
            onda.lineTo(152f, 200f)
            onda.close()
            p.shader = LinearGradient(0f, topo, 0f, 164f,
                Color.parseColor("#7DD8FF"), Color.parseColor("#1D8FD1"), Shader.TileMode.CLAMP)
            c.drawPath(onda, p)
            p.shader = null
            p.color = Color.argb(150, 255, 255, 255)
            val bolhas = arrayOf(floatArrayOf(84f, 0.35f, 5f), floatArrayOf(108f, 0.6f, 4f), floatArrayOf(96f, 0.82f, 3f))
            for (b in bolhas) {
                val yb = 160f - (160f - topo) * ((b[1] + fase * 0.15f) % 1f)
                if (yb > topo + 6f) c.drawCircle(b[0], yb, b[2], p)
            }
            c.restore()
        }

        p.style = Paint.Style.STROKE
        p.strokeWidth = 7f
        p.strokeJoin = Paint.Join.ROUND
        p.strokeCap = Paint.Cap.ROUND
        p.color = Color.parseColor("#14160F")
        c.drawPath(vidro, p)
        p.strokeWidth = 5f
        p.color = Color.argb(200, 255, 255, 255)
        c.drawLine(70f, 56f, 76f, 132f, p)

        if (festa) {
            p.style = Paint.Style.FILL
            p.color = Color.parseColor("#14160F")
            estrela(c, p, 30f, 52f, 10f)
            estrela(c, p, 164f, 46f, 12f)
            estrela(c, p, 160f, 140f, 8f)
        }
        return bmp
    }

    private fun estrela(c: Canvas, p: Paint, cx: Float, cy: Float, r: Float) {
        val path = Path()
        path.moveTo(cx, cy - r)
        path.quadTo(cx, cy, cx + r, cy)
        path.quadTo(cx, cy, cx, cy + r)
        path.quadTo(cx, cy, cx - r, cy)
        path.quadTo(cx, cy, cx, cy - r)
        c.drawPath(path, p)
    }

    // ------------------------------------------------------------ notificação

    fun criarCanal(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CANAL) != null) return
        val ch = NotificationChannel(CANAL, "Lembretes de água", NotificationManager.IMPORTANCE_HIGH)
        ch.description = "Avisos para beber água ao longo do dia, com a meta diária."
        ch.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        ch.enableVibration(true)
        ch.vibrationPattern = longArrayOf(0, 90, 70, 90)
        ch.setShowBadge(false)
        nm.createNotificationChannel(ch)
    }

    private fun builder(ctx: Context): Notification.Builder {
        criarCanal(ctx)
        return if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, CANAL)
        else Notification.Builder(ctx).setPriority(Notification.PRIORITY_HIGH)
    }

    private fun broadcast(ctx: Context, req: Int, acao: String, ml: Int = 0): PendingIntent =
        PendingIntent.getBroadcast(
            ctx, req,
            Intent(ctx, AguaAcaoReceiver::class.java).setAction(acao).putExtra("ml", ml),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun abrir(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx, REQ_ABRIR,
        Intent(ctx, MainActivity::class.java).setAction(ACAO_ABRIR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun icone(ctx: Context): Int {
        val id = ctx.resources.getIdentifier("ic_stat_agua", "drawable", ctx.packageName)
        return if (id != 0) id else ctx.applicationInfo.icon
    }

    private fun base(ctx: Context, e: Estado, titulo: String, texto: String, longo: String, frac: Float, fase: Float, festa: Boolean): Notification.Builder {
        val b = builder(ctx)
            .setSmallIcon(icone(ctx))
            .setColor(Color.parseColor("#1D8FD1"))
            .setLargeIcon(copo(frac, fase, festa))
            .setContentTitle(titulo)
            .setContentText(texto)
            .setStyle(Notification.BigTextStyle().bigText(longo).setSummaryText("Água • ${(frac * 100).toInt()}%"))
            .setProgress(max(1, e.meta), min(e.meta, (e.meta * frac).toInt()), false)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(abrir(ctx))
            .setAutoCancel(true)
            .setShowWhen(true)
        return b
    }

    private fun acoes(ctx: Context, b: Notification.Builder, e: Estado) {
        val c1 = e.copo
        val c2 = if (c1 >= 500) c1 * 2 else 500
        b.addAction(Notification.Action.Builder(null, "+${ml(c1)}", broadcast(ctx, REQ_ADD1, ACAO_ADD, c1)).build())
        b.addAction(Notification.Action.Builder(null, "+${ml(c2)}", broadcast(ctx, REQ_ADD2, ACAO_ADD, c2)).build())
        b.addAction(Notification.Action.Builder(null, "Depois", broadcast(ctx, REQ_DEPOIS, ACAO_DEPOIS)).build())
    }

    /** Mostra o lembrete de água com o progresso do dia. */
    fun mostrarLembrete(ctx: Context, teste: Boolean = false) {
        val e = estado(ctx)
        val titulo = when {
            teste -> "Assim chega o lembrete de água 💧"
            e.frac >= 0.75f -> gira(ctx, "iq", quasePronto)
            e.total == 0 -> gira(ctx, "ii", inicio)
            else -> gira(ctx, "ic", chamadas)
        }
        val curiosidade = gira(ctx, "iu", curiosidades)
        val longo = "${linhaProgresso(e)}\n${linhaSequencia(e)}\n💡 $curiosidade"
        val b = base(ctx, e, titulo, linhaProgresso(e), longo, e.frac, 0f, false)
        if (Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(max(15, e.intervalo - 2) * 60_000L)
        acoes(ctx, b, e)
        try {
            ctx.getSystemService(NotificationManager::class.java).notify(NOTIF_ID, b.build())
        } catch (_: Exception) {
        }
    }

    /**
     * Depois de um toque em "+250 ml": a água sobe no copo e a barra enche
     * em alguns quadros, e o aviso some sozinho; ao bater a meta, comemora.
     */
    fun animarGole(ctx: Context, antes: Estado, depois: Estado, gole: Int, fim: () -> Unit) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val h = Handler(Looper.getMainLooper())
        val quadros = 6
        val passo = 230L
        val viva = gira(ctx, "iv", vivas)
        for (i in 1..quadros) {
            h.postDelayed({
                val t = i / quadros.toFloat()
                val ease = 1f - (1f - t) * (1f - t)
                val frac = antes.frac + (depois.frac - antes.frac) * ease
                val ultimo = i == quadros
                val festa = ultimo && depois.bateu
                val titulo = when {
                    festa -> "🏆 Meta do dia batida!"
                    else -> "$viva +${ml(gole)}"
                }
                val texto = if (festa) "${ml(depois.total)} hoje • ${linhaSequenciaCurta(depois)}" else linhaProgresso(depois)
                val longo = if (festa) "Você bebeu ${ml(depois.total)} hoje.\n${linhaSequencia(depois)}\nAmanhã tem mais 💧"
                else "${linhaProgresso(depois)}\n${linhaSequencia(depois)}"
                val b = base(ctx, depois, titulo, texto, longo, frac, i * 0.5f, festa)
                    .setOnlyAlertOnce(true)
                if (ultimo && Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(if (festa) 20_000L else 5_000L)
                if (festa) b.setProgress(0, 0, false)
                try { nm.notify(NOTIF_ID, b.build()) } catch (_: Exception) {}
                if (ultimo) fim()
            }, passo * i)
        }
    }

    private fun linhaSequenciaCurta(e: Estado): String {
        val s = sequencia(e)
        return if (s >= 2) "🔥 $s dias seguidos" else "primeiro dia da sequência 🔥"
    }

    /** Registra um gole tocado na notificação (fica na fila até o app gravar). */
    fun registrar(ctx: Context, gole: Int, agora: Long = System.currentTimeMillis()) {
        val p = prefs(ctx)
        val pend = pendentes(p)
        pend.put(JSONArray().put(agora).put(gole))
        p.edit().putString("pend", pend.toString()).putLong("adiar", 0L).commit()
    }

    /**
     * Desfaz o último gole de hoje sem abrir o app. Se ele ainda está na
     * fila, sai da fila; se o app já o gravou, entra na fila um "desfazer"
     * (ml negativo) que o app aplica ao abrir. Devolve os ml desfeitos.
     */
    fun desfazer(ctx: Context, agora: Long = System.currentTimeMillis()): Int {
        val p = prefs(ctx)
        val pend = pendentes(p)
        val hoje = dia(agora)
        for (i in pend.length() - 1 downTo 0) {
            val e = pend.optJSONArray(i) ?: continue
            if (dia(e.optLong(0)) == hoje && e.optInt(1) > 0) {
                val gole = e.optInt(1)
                val nova = JSONArray()
                for (k in 0 until pend.length()) if (k != i) nova.put(pend.get(k))
                p.edit().putString("pend", nova.toString()).commit()
                return gole
            }
        }
        val ultimo = p.getInt("ultimoMl", 0)
        if ((p.getString("dia", "") ?: "") == hoje && ultimo > 0 && p.getInt("base", 0) >= ultimo) {
            pend.put(JSONArray().put(agora).put(-ultimo))
            // Só um desfazer por vez do que já foi gravado: o app informa o próximo.
            p.edit().putString("pend", pend.toString()).putInt("ultimoMl", 0).commit()
            return ultimo
        }
        return 0
    }

    /** Entrega ao app os goles da fila e a esvazia. */
    fun drenar(ctx: Context): List<List<Long>> {
        val p = prefs(ctx)
        val pend = pendentes(p)
        val out = ArrayList<List<Long>>()
        for (i in 0 until pend.length()) {
            val e = pend.optJSONArray(i) ?: continue
            out.add(listOf(e.optLong(0), e.optLong(1)))
        }
        p.edit().putString("pend", "[]").commit()
        return out
    }
}

/** Disparo do alarme de água; também rearma ao ligar o celular, atualizar o app ou mudar o relógio. */
class AguaAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            val agora = System.currentTimeMillis()
            if (intent.action == Agua.ACAO_DISPARO) {
                val e = Agua.estado(context, agora)
                val p = Agua.prefs(context)
                if (e.adiar in 1..agora) p.edit().putLong("adiar", 0L).apply()
                val bebeuAgora = Agua.dia(e.ultimo) == Agua.dia(agora) && agora - e.ultimo < e.intervalo * 30_000L
                if (e.on && !e.bateu && !bebeuAgora) Agua.mostrarLembrete(context)
                Agua.armar(context, agora + 1000)
            } else {
                Agua.armar(context, agora)
            }
            AguaWidgetUi.atualizar(context)
        } catch (_: Exception) {
        }
    }
}

/** Botões da notificação de água. */
class AguaAcaoReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val nm = context.getSystemService(NotificationManager::class.java)
        try {
            when (intent.action) {
                Agua.ACAO_ADD -> {
                    val gole = intent.getIntExtra("ml", 0)
                    if (gole <= 0) return
                    val antes = Agua.estado(context)
                    Agua.registrar(context, gole)
                    val depois = Agua.estado(context)
                    Agua.armar(context)
                    AguaBridge.avisarMudanca()
                    AguaWidgetUi.atualizar(context)
                    val pr = goAsync()
                    Agua.animarGole(context, antes, depois, gole) {
                        try { pr.finish() } catch (_: Exception) {}
                    }
                }
                Agua.ACAO_DEPOIS -> {
                    nm.cancel(Agua.NOTIF_ID)
                    Agua.prefs(context).edit()
                        .putLong("adiar", System.currentTimeMillis() + 30 * 60_000L).commit()
                    Agua.armar(context)
                }
            }
        } catch (_: Exception) {
        }
    }
}

/** Canal entre o app (Flutter) e os lembretes de água. */
object AguaBridge {
    private var canal: MethodChannel? = null
    private var abrirPendente = false

    fun avisarMudanca() {
        try { canal?.invokeMethod("mudou", null) } catch (_: Exception) {}
    }

    /** Toque na notificação de água: o app abre direto na tela da água. */
    fun aoAbrir(intent: Intent?) {
        if (intent?.action != Agua.ACAO_ABRIR) return
        abrirPendente = true
        try { canal?.invokeMethod("abrir", null) } catch (_: Exception) {}
    }

    fun registrar(ctx: Context, engine: FlutterEngine) {
        val app = ctx.applicationContext
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, "meu_remedio/agua")
        canal = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "estado" -> {
                        val a = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        fun i(k: String, d: Int) = (a[k] as? Number)?.toInt() ?: d
                        val ed = Agua.prefs(app).edit()
                            .putBoolean("on", a["on"] as? Boolean ?: false)
                            .putInt("meta", i("meta", 2000))
                            .putInt("copo", i("copo", 250))
                            .putInt("ini", i("ini", 480))
                            .putInt("fim", i("fim", 1320))
                            .putInt("intervalo", i("intervalo", 60))
                            .putString("dia", a["dia"] as? String ?: "")
                            .putInt("base", i("base", 0))
                            .putLong("ultimo", (a["ultimo"] as? Number)?.toLong() ?: 0L)
                            .putInt("seq", i("seq", 0))
                            .putInt("ultimoMl", i("ultimoMl", 0))
                        ed.commit()
                        AguaWidgetUi.atualizar(app)
                        val e = Agua.estado(app)
                        if (!e.on || e.bateu) {
                            app.getSystemService(NotificationManager::class.java).cancel(Agua.NOTIF_ID)
                        }
                        result.success(Agua.armar(app))
                    }
                    "drenar" -> result.success(Agua.drenar(app))
                    "fixarWidget" -> result.success(AguaWidgetUi.fixar(app))
                    "widgets" -> result.success(AguaWidgetUi.quantos(app))
                    "testar" -> {
                        Agua.mostrarLembrete(app, teste = true)
                        result.success(true)
                    }
                    "abrirPendente" -> {
                        result.success(abrirPendente)
                        abrirPendente = false
                    }
                    "canalAtivo" -> {
                        if (Build.VERSION.SDK_INT >= 26) {
                            val nm = app.getSystemService(NotificationManager::class.java)
                            val ch2 = nm.getNotificationChannel(Agua.CANAL)
                            result.success(nm.areNotificationsEnabled() && (ch2 == null || ch2.importance != NotificationManager.IMPORTANCE_NONE))
                        } else result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("erro", e.message, null)
            }
        }
    }
}

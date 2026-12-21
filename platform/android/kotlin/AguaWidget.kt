package br.com.meuremedio.meu_remedio

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Widget "Água do dia" na tela inicial.
 *
 * * Mostra o copo com o nível real do dia, o total, a barra até a meta, a
 *   sequência de dias e quando foi o último gole.
 * * Três goles rápidos (o copo configurado no app, um menor e um maior) e
 *   "desfazer" — tudo sem abrir o app. Ao tocar, a água sobe no copo, o
 *   número conta até o novo total e aparece a confirmação; ao bater a meta,
 *   o copo comemora.
 * * Toque no copo ou no texto: abre o app direto na tela da água.
 * * Usa a mesma fila de goles da notificação de água (Agua.registrar), que o
 *   app grava ao abrir — nada se perde com o app fechado.
 * * Dois tamanhos: completo (4x2) e compacto (2x2), escolhidos pela largura.
 */
class AguaWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        AguaWidgetUi.atualizar(context, ids = ids)
        AguaWidgetUi.agendarVirada(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        AguaWidgetUi.atualizar(context, ids = intArrayOf(id))
    }

    override fun onEnabled(context: Context) {
        AguaWidgetUi.agendarVirada(context)
    }

    override fun onDisabled(context: Context) {
        AguaWidgetUi.cancelarVirada(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            AguaWidgetUi.ACAO_GOLE -> {
                val gole = intent.getIntExtra("ml", 0)
                if (gole <= 0) return
                try {
                    val antes = Agua.estado(context)
                    Agua.registrar(context, gole)
                    val depois = Agua.estado(context)
                    Agua.armar(context)
                    // O lembrete de água na barra já não faz sentido: bebeu agora.
                    context.getSystemService(NotificationManager::class.java).cancel(Agua.NOTIF_ID)
                    AguaBridge.avisarMudanca()
                    val pr = goAsync()
                    val msg = if (!antes.bateu && depois.bateu) "🏆 Meta do dia batida!" else "✓ +${AguaWidgetUi.ml(gole)} registrado"
                    AguaWidgetUi.animar(context, antes, depois, msg) {
                        try { pr.finish() } catch (_: Exception) {}
                    }
                } catch (_: Exception) {
                }
            }
            AguaWidgetUi.ACAO_DESFAZER -> {
                try {
                    val antes = Agua.estado(context)
                    val tirou = Agua.desfazer(context)
                    val depois = Agua.estado(context)
                    if (tirou > 0) {
                        Agua.armar(context)
                        AguaBridge.avisarMudanca()
                    }
                    val pr = goAsync()
                    val msg = if (tirou > 0) "↩ ${AguaWidgetUi.ml(tirou)} desfeito" else "Nada para desfazer agora"
                    AguaWidgetUi.animar(context, antes, depois, msg) {
                        try { pr.finish() } catch (_: Exception) {}
                    }
                } catch (_: Exception) {
                }
            }
            AguaWidgetUi.ACAO_VIRADA -> {
                AguaWidgetUi.atualizar(context)
                AguaWidgetUi.agendarVirada(context)
            }
            else -> super.onReceive(context, intent)
        }
    }
}

object AguaWidgetUi {
    const val ACAO_GOLE = "br.com.meuremedio.agua.widget.GOLE"
    const val ACAO_DESFAZER = "br.com.meuremedio.agua.widget.DESFAZER"
    const val ACAO_VIRADA = "br.com.meuremedio.agua.widget.VIRADA"
    private const val REQ_BASE = 1700100

    private val ptBR = Locale("pt", "BR")

    fun ml(v: Int): String {
        if (v >= 1000) {
            val s = v.toString()
            return "${s.substring(0, s.length - 3)}.${s.substring(s.length - 3)} ml"
        }
        return "$v ml"
    }

    private fun ids(ctx: Context): IntArray = try {
        AppWidgetManager.getInstance(ctx).getAppWidgetIds(ComponentName(ctx, AguaWidget::class.java))
    } catch (_: Exception) {
        IntArray(0)
    }

    /** Os três goles rápidos a partir do copo configurado no app. */
    fun goles(copo: Int): IntArray {
        fun r50(v: Double) = max(50, ((v / 50.0).roundToInt()) * 50)
        val c = copo.coerceIn(50, 1500)
        var menor = r50(c * 0.6)
        if (menor >= c) menor = max(50, c - 50)
        val maior = min(1500, max(c + 50, r50(c * 2.0)))
        return intArrayOf(menor, c, maior)
    }

    private fun compacto(mgr: AppWidgetManager, id: Int): Boolean = try {
        val o = mgr.getAppWidgetOptions(id)
        val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
        w in 1..199
    } catch (_: Exception) {
        false
    }

    // ------------------------------------------------------------ toques

    private fun gole(ctx: Context, slot: Int, ml: Int): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQ_BASE + slot,
        Intent(ctx, AguaWidget::class.java).setAction(ACAO_GOLE).putExtra("ml", ml),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun desfazerPi(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQ_BASE + 9,
        Intent(ctx, AguaWidget::class.java).setAction(ACAO_DESFAZER),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun abrirPi(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx, REQ_BASE + 10,
        Intent(ctx, MainActivity::class.java).setAction(Agua.ACAO_ABRIR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    // ------------------------------------------------------------ desenho

    private fun totalTexto(total: Int, meta: Int, compacto: Boolean): CharSequence {
        val sb = SpannableStringBuilder()
        val forte = ml(total)
        sb.append(forte)
        sb.setSpan(StyleSpan(Typeface.BOLD), 0, forte.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (!compacto) {
            val start = sb.length
            sb.append("  de ${ml(meta)}")
            sb.setSpan(RelativeSizeSpan(0.55f), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            sb.setSpan(StyleSpan(Typeface.NORMAL), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        return sb
    }

    private fun linhaInfo(e: Agua.Estado, agora: Long): String {
        if (e.bateu) {
            val s = Agua.sequencia(e)
            return if (s >= 2) "Meta batida! 🔥 $s dias seguidos" else "Meta batida! Amanhã tem mais 💧"
        }
        val ultimoHoje = e.ultimo > 0 && Agua.dia(e.ultimo) == Agua.dia(agora)
        val falta = "Faltam ${ml(e.falta)}"
        if (!ultimoHoje) return "$falta • ainda sem goles hoje"
        val min = ((agora - e.ultimo) / 60_000L).toInt()
        val quando = when {
            min < 1 -> "agora"
            min < 60 -> "há $min min"
            else -> "às " + SimpleDateFormat("HH:mm", ptBR).format(Date(e.ultimo))
        }
        return "$falta • último gole $quando"
    }

    private fun montar(
        ctx: Context, compacto: Boolean, e: Agua.Estado, frac: Float, total: Int,
        fase: Float, festa: Boolean, aviso: String?, agora: Long,
    ): RemoteViews {
        val v = RemoteViews(ctx.packageName, if (compacto) R.layout.agua_widget_p else R.layout.agua_widget)
        v.setImageViewBitmap(R.id.aw_copo, Agua.copo(frac, fase, festa, px = if (compacto) 168 else 216))
        v.setTextViewText(R.id.aw_total, totalTexto(total, e.meta, compacto))
        v.setProgressBar(R.id.aw_barra, 1000, (frac.coerceIn(0f, 1f) * 1000).toInt(), false)
        val pct = if (e.meta > 0) min(999, (total * 100f / e.meta).roundToInt()) else 0
        val g = goles(e.copo)
        val abrir = abrirPi(ctx)
        v.setOnClickPendingIntent(R.id.aw_topo, abrir)
        v.setOnClickPendingIntent(R.id.aw_copo, abrir)
        v.setTextViewText(R.id.aw_b2, "+${ml(g[1])}")
        v.setOnClickPendingIntent(R.id.aw_b2, gole(ctx, 2, g[1]))
        if (compacto) {
            v.setTextViewText(R.id.aw_info, aviso ?: if (e.bateu) "Meta batida! 🏆" else "de ${ml(e.meta)} • $pct%")
        } else {
            v.setTextViewText(R.id.aw_titulo, if (e.bateu) "Água hoje • $pct% 🏆" else "Água hoje • $pct%")
            val s = Agua.sequencia(e)
            if (s >= 1) {
                v.setViewVisibility(R.id.aw_seq, View.VISIBLE)
                v.setTextViewText(R.id.aw_seq, "🔥 $s")
            } else {
                v.setViewVisibility(R.id.aw_seq, View.GONE)
            }
            v.setTextViewText(R.id.aw_info, aviso ?: linhaInfo(e, agora))
            v.setTextViewText(R.id.aw_b1, "+${ml(g[0])}")
            v.setTextViewText(R.id.aw_b3, "+${ml(g[2])}")
            v.setOnClickPendingIntent(R.id.aw_b1, gole(ctx, 1, g[0]))
            v.setOnClickPendingIntent(R.id.aw_b3, gole(ctx, 3, g[2]))
            v.setOnClickPendingIntent(R.id.aw_desfazer, desfazerPi(ctx))
        }
        return v
    }

    private fun desenhar(
        ctx: Context, ids: IntArray, e: Agua.Estado, frac: Float, total: Int,
        fase: Float, festa: Boolean, aviso: String?,
    ) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val agora = System.currentTimeMillis()
        for (id in ids) {
            try {
                mgr.updateAppWidget(id, montar(ctx, compacto(mgr, id), e, frac, total, fase, festa, aviso, agora))
            } catch (_: Exception) {
            }
        }
    }

    /** Redesenha com o estado atual (sem animação). */
    fun atualizar(ctx: Context, ids: IntArray? = null) {
        val alvo = ids ?: ids(ctx)
        if (alvo.isEmpty()) return
        val e = Agua.estado(ctx)
        desenhar(ctx, alvo, e, e.frac, e.total, 0f, e.bateu, null)
    }

    /**
     * Animação de um gole (ou desfazer): a água sobe/desce no copo, a onda
     * balança, o número conta até o novo total e a confirmação aparece por
     * alguns segundos antes de voltar à linha normal.
     */
    fun animar(ctx: Context, antes: Agua.Estado, depois: Agua.Estado, aviso: String, fim: () -> Unit) {
        val alvo = ids(ctx)
        if (alvo.isEmpty()) {
            fim()
            return
        }
        val h = Handler(Looper.getMainLooper())
        val quadros = 9
        val passo = 85L
        for (i in 1..quadros) {
            h.postDelayed({
                val t = i / quadros.toFloat()
                val ease = 1f - (1f - t) * (1f - t) * (1f - t)
                val frac = antes.frac + (depois.frac - antes.frac) * ease
                val total = (antes.total + (depois.total - antes.total) * ease).roundToInt()
                val ultimo = i == quadros
                desenhar(ctx, alvo, depois, frac, if (ultimo) depois.total else total, i * 0.45f, ultimo && depois.bateu, aviso)
            }, passo * i)
        }
        // A onda ainda balança um pouco e a confirmação fica visível.
        for (k in 1..4) {
            h.postDelayed({
                desenhar(ctx, alvo, depois, depois.frac, depois.total, quadros * 0.45f + k * 0.35f, depois.bateu, aviso)
            }, passo * quadros + 180L * k)
        }
        h.postDelayed({
            try { atualizar(ctx, alvo) } finally { fim() }
        }, passo * quadros + 3200L)
    }

    // ------------------------------------------------------------ virada do dia

    private fun viradaPi(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQ_BASE + 20,
        Intent(ctx, AguaWidget::class.java).setAction(ACAO_VIRADA),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Zera o copo logo depois da meia-noite (sem alarme exato: não precisa). */
    fun agendarVirada(ctx: Context) {
        try {
            val c = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 30)
                set(Calendar.MILLISECOND, 0)
            }
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            if (Build.VERSION.SDK_INT >= 23) {
                am.setAndAllowWhileIdle(AlarmManager.RTC, c.timeInMillis, viradaPi(ctx))
            } else {
                am.set(AlarmManager.RTC, c.timeInMillis, viradaPi(ctx))
            }
        } catch (_: Exception) {
        }
    }

    fun cancelarVirada(ctx: Context) {
        try {
            (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(viradaPi(ctx))
        } catch (_: Exception) {
        }
    }

    /** Pede ao launcher para colocar o widget na tela inicial (Android 8+). */
    fun fixar(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        return try {
            val mgr = AppWidgetManager.getInstance(ctx)
            if (!mgr.isRequestPinAppWidgetSupported) return false
            mgr.requestPinAppWidget(ComponentName(ctx, AguaWidget::class.java), null, null)
        } catch (_: Exception) {
            false
        }
    }

    fun quantos(ctx: Context): Int = ids(ctx).size
}

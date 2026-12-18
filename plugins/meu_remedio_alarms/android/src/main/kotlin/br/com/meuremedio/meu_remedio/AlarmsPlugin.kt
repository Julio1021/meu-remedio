package br.com.meuremedio.meu_remedio

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Ponte do motor nativo de lembretes para o Dart.
 *
 * Plugin local (plugins/meu_remedio_alarms): o Flutter o registra em
 * todos os engines, então existe também no isolate de fundo que trata
 * TOMEI/ADIAR com o app fechado — é ele que reagenda os próximos
 * lembretes depois da resposta.
 */
class AlarmsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    companion object {
        @Volatile
        private var checked = false
    }

    private var channel: MethodChannel? = null
    private var context: Context? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        // Uma vez por processo, antes de qualquer rearmação: o celular
        // apagou os alarmes enquanto o app estava fechado?
        if (!checked) {
            checked = true
            try {
                AlarmEngine.checkWiped(binding.applicationContext)
            } catch (_: Exception) {
            }
        }
        channel = MethodChannel(binding.binaryMessenger, "meu_remedio/alarmes").also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = context
        if (ctx == null) {
            result.error("sem_contexto", "Motor de lembretes indisponível", null)
            return
        }
        try {
            when (call.method) {
                "sync" -> {
                    val list = call.arguments as? List<*> ?: emptyList<Any?>()
                    val entries = list.mapNotNull { (it as? Map<*, *>)?.let { m -> toJson(m) } }
                    result.success(AlarmEngine.syncDoses(ctx, entries))
                }
                "schedule" -> {
                    val map = call.arguments as? Map<*, *>
                    if (map == null) {
                        result.error("argumento", "Lembrete inválido", null)
                    } else {
                        result.success(AlarmEngine.scheduleOne(ctx, toJson(map)))
                    }
                }
                "cancel" -> {
                    val list = call.arguments as? List<*> ?: emptyList<Any?>()
                    AlarmEngine.cancel(ctx, list.mapNotNull { (it as? Number)?.toInt() })
                    result.success(true)
                }
                "cancelAll" -> {
                    AlarmEngine.cancelAll(ctx)
                    result.success(true)
                }
                "diag" -> result.success(AlarmEngine.diag(ctx))
                "health" -> result.success(AlarmEngine.health(ctx))
                "clearWiped" -> {
                    AlarmEngine.clearWiped(ctx)
                    result.success(true)
                }
                "setGuardian" -> {
                    GuardianService.setEnabled(ctx, call.arguments as? Boolean ?: true)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("erro", e.message, null)
        }
    }

    private fun toJson(map: Map<*, *>): JSONObject {
        val obj = JSONObject()
        for ((k, v) in map) obj.put(k.toString(), wrap(v))
        return obj
    }

    private fun wrap(v: Any?): Any = when (v) {
        null -> JSONObject.NULL
        is Map<*, *> -> toJson(v)
        is List<*> -> JSONArray().also { arr -> for (item in v) arr.put(wrap(item)) }
        else -> v
    }
}

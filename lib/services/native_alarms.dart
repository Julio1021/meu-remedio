import 'dart:io';

import 'package:flutter/services.dart';

/// Resultado de armar lembretes no motor nativo.
class NativeArmResult {
  final int armed;

  /// False quando o Android não deixou usar alarme exato/despertador e o
  /// lembrete caiu para o modo inexato (pode atrasar).
  final bool exact;
  const NativeArmResult(this.armed, this.exact);
}

/// Ponte para o motor nativo de lembretes (Android).
///
/// O caminho principal de entrega é nativo: o plano fica gravado no
/// Android e cada dose dispara por um receiver próprio, sem depender de o
/// Flutter acordar com o app fechado. Fora do Android (ou se a ponte não
/// responder, ex.: isolate sem o plugin), devolve null e quem chama usa o
/// caminho antigo pelo plugin de notificações.
class NativeAlarms {
  static const _ch = MethodChannel('meu_remedio/alarmes');

  static Future<NativeArmResult?> _arm(String method, Object? args) async {
    if (!Platform.isAndroid) return null;
    try {
      final r = await _ch.invokeMapMethod<String, Object?>(method, args);
      if (r == null) return null;
      return NativeArmResult((r['armed'] as num?)?.toInt() ?? 0, r['exact'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Sincroniza o plano de doses (grava e rearma todos; cancela os que
  /// saíram do plano).
  static Future<NativeArmResult?> sync(List<Map<String, Object?>> entries) => _arm('sync', entries);

  /// Agenda um lembrete avulso (teste, adiamento, resumo, avisos).
  static Future<NativeArmResult?> schedule(Map<String, Object?> entry) => _arm('schedule', entry);

  static Future<void> cancel(List<int> ids) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('cancel', ids);
    } catch (_) {}
  }

  static Future<void> cancelAll() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('cancelAll');
    } catch (_) {}
  }

  /// Liga/desliga a proteção dos lembretes (serviço discreto que mantém o
  /// app vivo com a tela desligada). Chamar com o app aberto.
  static Future<void> setGuardian(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('setGuardian', on);
    } catch (_) {}
  }

  /// Investigação: se o celular apagou os alarmes com o app fechado e como
  /// o Android registrou os últimos encerramentos do app.
  static Future<Map<String, Object?>> health() async {
    if (!Platform.isAndroid) return const {};
    try {
      return await _ch.invokeMapMethod<String, Object?>('health') ?? const {};
    } catch (_) {
      return const {};
    }
  }

  static Future<void> clearWiped() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('clearWiped');
    } catch (_) {}
  }

  /// Diagnóstico: quantos lembretes estão gravados/armados no Android.
  static Future<Map<String, Object?>> diag() async {
    if (!Platform.isAndroid) return const {};
    try {
      return await _ch.invokeMapMethod<String, Object?>('diag') ?? const {};
    } catch (_) {
      return const {};
    }
  }
}

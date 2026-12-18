import 'dart:io';

import 'package:flutter/services.dart';

/// Acesso a ajustes do Android que o plugin de notificações não cobre:
/// otimização de bateria, tela cheia sobre a tela bloqueada e atalhos para
/// as telas de configuração do sistema. Fora do Android tudo responde "ok".
class SystemBridge {
  static const _ch = MethodChannel('meu_remedio/sistema');

  static Future<T?> _call<T>(String method, [Object? args]) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<T>(method, args);
    } catch (_) {
      return null;
    }
  }

  /// Se o app está fora da otimização de bateria (pode rodar sem restrição).
  static Future<bool> isIgnoringBatteryOptimizations() async =>
      await _call<bool>('isIgnoringBatteryOptimizations') ?? true;

  static Future<void> requestIgnoreBatteryOptimizations() => _call<bool>('requestIgnoreBatteryOptimizations');

  /// Android 14+: permissão para abrir o alarme em tela cheia.
  static Future<bool> canUseFullScreenIntent() async => await _call<bool>('canUseFullScreenIntent') ?? true;

  static Future<void> openFullScreenIntentSettings() => _call<bool>('openFullScreenIntentSettings');

  static Future<void> openNotificationSettings() => _call<bool>('openNotificationSettings');

  /// Abre o ajuste de um canal de notificação do app (Android 8+).
  static Future<void> openChannelSettings(String channelId) => _call<bool>('openChannelSettings', channelId);

  /// Abre a tela de inicialização automática do fabricante (Asus, Xiaomi e
  /// outros). Devolve false quando não existe e abriu os detalhes do app.
  /// O que o Android diz sobre a entrega das notificações (diagnóstico).
  static Future<Map<String, dynamic>> notifDiag() async {
    final m = await _call<Map<Object?, Object?>>('notifDiag');
    return {for (final e in (m ?? const {}).entries) '${e.key}': e.value};
  }

  /// Posta um aviso montado direto pelo Android; devolve "ok" ou o erro.
  static Future<String> postNativeTest(String channelId) async =>
      await _call<String>('postNativeTest', channelId) ?? 'sem resposta';

  /// Abre o ajuste do Não perturbe.
  static Future<void> openDndSettings() => _call<bool>('openDndSettings');

  /// Se o app tem acesso ao "Não perturbe" (opcional).
  static Future<bool> hasDndAccess() async => await _call<bool>('hasDndAccess') ?? true;

  /// Abre a lista de apps com acesso ao "Não perturbe".
  static Future<void> openDndAccessSettings() => _call<bool>('openDndAccessSettings');

  static Future<bool> openAutoStart() async => await _call<bool>('openAutoStart') ?? false;

  static Future<void> openAppDetails() => _call<bool>('openAppDetails');

  static Future<bool> isPowerSaveMode() async => await _call<bool>('isPowerSaveMode') ?? false;

  static Future<String> manufacturer() async => await _call<String>('manufacturer') ?? '';

  /// Se a tela está bloqueada agora.
  static Future<bool> isKeyguardLocked() async => await _call<bool>('isKeyguardLocked') ?? false;

  /// Deixa (ou não) o app aparecer por cima da tela bloqueada — usado só
  /// enquanto a tela de alarme da dose está aberta.
  static Future<void> setShowOverLockScreen(bool on) => _call<bool>('setShowOverLockScreen', on);

  /// Se o alarme abriu o app com a tela bloqueada (consulta uma única vez).
  static Future<bool> wasLockedAtAlarm() async => await _call<bool>('wasLockedAtAlarm') ?? false;

  /// Manda o app para o fundo (volta à tela bloqueada após responder).
  static Future<void> moveToBack() => _call<bool>('moveToBack');

  /// Toca um som de res/raw (prévia do som dos lembretes). [alarm] usa o
  /// volume de alarme, como o lembrete de verdade.
  static Future<void> playSound(String name, {bool alarm = true}) =>
      _call<bool>('playSound', {'name': name, 'alarm': alarm});

  static Future<void> stopSound() => _call<bool>('stopSound');
}

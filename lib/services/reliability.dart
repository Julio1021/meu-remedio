import 'dart:io';

import '../data/settings.dart';
import 'notification_service.dart';
import 'system_bridge.dart';

/// Diagnóstico de tudo que pode impedir um lembrete de tocar no Android.
class ReliabilityReport {
  final bool notifications;
  final bool exactAlarms;
  final bool batteryUnrestricted;
  final bool fullScreenAllowed;
  final bool fullScreenWanted;
  final bool powerSave;
  final String manufacturer;
  final int scheduled;
  final DateTime? nextReminder;
  final String? lastError;

  /// Problema no canal dos lembretes de dose (desligado ou prioridade baixa).
  final String? channelProblem;

  /// Canal dos lembretes de dose, para abrir o ajuste certo no Android.
  final String? channelId;

  const ReliabilityReport({
    required this.notifications,
    required this.exactAlarms,
    required this.batteryUnrestricted,
    required this.fullScreenAllowed,
    required this.fullScreenWanted,
    required this.powerSave,
    required this.manufacturer,
    required this.scheduled,
    required this.nextReminder,
    required this.lastError,
    this.channelProblem,
    this.channelId,
  });

  /// Itens obrigatórios que estão faltando.
  int get problems =>
      (notifications ? 0 : 1) +
      (exactAlarms ? 0 : 1) +
      (channelProblem == null ? 0 : 1) +
      (batteryUnrestricted ? 0 : 1) +
      (fullScreenWanted && !fullScreenAllowed ? 1 : 0);

  bool get allGood => problems == 0;

  /// Dica específica do fabricante (alguns encerram apps em segundo plano).
  String? get vendorTip {
    final m = manufacturer.toLowerCase();
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return 'Xiaomi/Redmi/POCO: em Configurações › Apps › Meu Remédio, ative "Início automático" e em "Economia de bateria" escolha "Sem restrições".';
    }
    if (m.contains('asus')) {
      return 'Asus: libere a "Inicialização automática" do Meu Remédio (botão abaixo) e, em Configurações › Apps › Meu Remédio › Bateria, '
          'escolha "Sem restrições". Sem isso, com o app fechado, o celular pode impedir que o lembrete apareça.';
    }
    if (m.contains('samsung')) {
      return 'Samsung: em Configurações › Bateria › Limites de uso em segundo plano, confira se o Meu Remédio não está em "Apps em suspensão".';
    }
    if (m.contains('motorola')) {
      return 'Motorola: em Configurações › Apps › Meu Remédio › Bateria, escolha "Sem restrições".';
    }
    if (m.contains('oppo') || m.contains('realme') || m.contains('oneplus') || m.contains('vivo')) {
      return 'Em Configurações › Apps › Meu Remédio, permita "Início automático" e "Executar em segundo plano".';
    }
    if (m.contains('huawei') || m.contains('honor')) {
      return 'Huawei/Honor: em Bateria › Inicialização de apps, deixe o Meu Remédio em "Gerenciar manualmente" com tudo ativado.';
    }
    return null;
  }

  /// Fabricantes com tela própria de inicialização automática.
  bool get hasAutoStartScreen {
    final m = manufacturer.toLowerCase();
    return ['asus', 'xiaomi', 'redmi', 'poco', 'oppo', 'realme', 'oneplus', 'vivo', 'huawei', 'honor'].any(m.contains);
  }

  static Future<ReliabilityReport> check(NotificationService n, AppSettings s) async {
    final perm = await n.permissionState();
    final android = Platform.isAndroid;
    return ReliabilityReport(
      notifications: perm.notificationsEnabled,
      exactAlarms: perm.exactAlarmsAllowed,
      batteryUnrestricted: android ? await SystemBridge.isIgnoringBatteryOptimizations() : true,
      fullScreenAllowed: android ? await SystemBridge.canUseFullScreenIntent() : true,
      fullScreenWanted: s.fullScreen,
      powerSave: android ? await SystemBridge.isPowerSaveMode() : false,
      manufacturer: android ? await SystemBridge.manufacturer() : '',
      scheduled: n.lastScheduledCount,
      nextReminder: n.nextReminderAt,
      lastError: n.lastError,
      channelProblem: android && perm.notificationsEnabled ? await n.doseChannelProblem(s) : null,
      channelId: android ? n.doseChannelId(s) : null,
    );
  }
}

import 'dart:io';

import '../data/settings.dart';
import 'native_alarms.dart';
import 'notification_service.dart';
import 'system_bridge.dart';

/// Um encerramento do app registrado pelo Android (Android 11+).
class AppExit {
  final int reason;
  final String description;
  final DateTime at;
  const AppExit(this.reason, this.description, this.at);

  /// Encerramentos que apagam todos os alarmes do app.
  bool get wipesAlarms => reason == 10 || reason == 11;

  /// Fechado pela lista de apps recentes.
  bool get fromRecents => description.toLowerCase().contains('remove task');

  String get label {
    switch (reason) {
      case 10:
        return 'Fechado à força (forçar parada ou limpeza do celular). Isso apaga os alarmes.';
      case 11:
        return 'Parado pelo gerenciador de tarefas. Isso apaga os alarmes.';
      case 1:
        return 'O app terminou normalmente.';
      case 3:
        return 'Encerrado por falta de memória.';
      case 4:
      case 5:
        return 'O app travou.';
      case 6:
        return 'O app parou de responder.';
      case 8:
        return 'Encerrado após mudança de permissão.';
      case 9:
        return 'Encerrado pelo celular por uso de bateria.';
      case 14:
        return 'Congelado pelo celular para economizar bateria.';
      case 15:
      case 16:
        return 'Atualização do app.';
      default:
        if (fromRecents) return 'Fechado pela lista de apps recentes.';
        return 'Encerrado pelo sistema.';
    }
  }
}

/// Diagnóstico de tudo que pode impedir um lembrete de tocar no Android.
class ReliabilityReport {
  final bool notifications;
  final bool exactAlarms;
  final bool batteryUnrestricted;
  final bool fullScreenAllowed;
  final bool fullScreenWanted;
  final bool powerSave;

  /// Acesso opcional ao "Não perturbe" (não conta como problema).
  final bool dndAccess;
  final String manufacturer;
  final int scheduled;
  final DateTime? nextReminder;
  final String? lastError;

  /// Problema no canal dos lembretes de dose (desligado ou prioridade baixa).
  final String? channelProblem;

  /// Canal dos lembretes de dose, para abrir o ajuste certo no Android.
  final String? channelId;

  /// Quando o celular apagou os alarmes com o app fechado (e quantos).
  final DateTime? wipedAt;
  final int wipedCount;

  /// Últimos encerramentos do app, do mais recente ao mais antigo.
  final List<AppExit> exits;

  /// Os alarmes foram apagados nos últimos 7 dias.
  bool get recentlyWiped => wipedAt != null && DateTime.now().difference(wipedAt!).inDays < 7;

  const ReliabilityReport({
    this.wipedAt,
    this.wipedCount = 0,
    this.exits = const [],
    required this.notifications,
    required this.exactAlarms,
    required this.batteryUnrestricted,
    required this.fullScreenAllowed,
    required this.fullScreenWanted,
    required this.powerSave,
    this.dndAccess = true,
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
      (recentlyWiped ? 1 : 0) +
      (fullScreenWanted && !fullScreenAllowed ? 1 : 0);

  bool get allGood => problems == 0;

  /// Dica específica do fabricante (alguns encerram apps em segundo plano).
  String? get vendorTip {
    final m = manufacturer.toLowerCase();
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return 'Xiaomi/Redmi/POCO: em Configurações › Apps › Meu Remédio, ative "Início automático" e em "Economia de bateria" escolha "Sem restrições".';
    }
    if (m.contains('asus')) {
      return 'Asus: 1) libere a "Inicialização automática" do Meu Remédio (botão abaixo); '
          '2) em Configurações › Apps › Meu Remédio › Bateria, escolha "Sem restrições"; '
          '3) nos apps recentes, toque no cadeado do Meu Remédio (ou segure o card e escolha "Travar") e evite "Limpar tudo". '
          'Sem o cadeado, fechar o app pelos recentes pode encerrá-lo à força e apagar os lembretes.';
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
    final h = android ? await NativeAlarms.health() : const <String, Object?>{};
    final wipedMs = (h['wipedAt'] as num?)?.toInt() ?? 0;
    final exits = <AppExit>[
      for (final e in (h['exits'] as List?) ?? const [])
        if (e is Map)
          AppExit(
            (e['reason'] as num?)?.toInt() ?? 0,
            '${e['description'] ?? ''}',
            DateTime.fromMillisecondsSinceEpoch((e['at'] as num?)?.toInt() ?? 0),
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return ReliabilityReport(
      wipedAt: wipedMs > 0 ? DateTime.fromMillisecondsSinceEpoch(wipedMs) : null,
      wipedCount: (h['wipedCount'] as num?)?.toInt() ?? 0,
      exits: exits,
      notifications: perm.notificationsEnabled,
      exactAlarms: perm.exactAlarmsAllowed,
      batteryUnrestricted: android ? await SystemBridge.isIgnoringBatteryOptimizations() : true,
      fullScreenAllowed: android ? await SystemBridge.canUseFullScreenIntent() : true,
      fullScreenWanted: s.fullScreen,
      powerSave: android ? await SystemBridge.isPowerSaveMode() : false,
      dndAccess: android ? await SystemBridge.hasDndAccess() : true,
      manufacturer: android ? await SystemBridge.manufacturer() : '',
      scheduled: n.lastScheduledCount,
      nextReminder: n.nextReminderAt,
      lastError: n.lastError,
      channelProblem: android && perm.notificationsEnabled ? await n.doseChannelProblem(s) : null,
      channelId: android ? n.doseChannelId(s) : null,
    );
  }
}

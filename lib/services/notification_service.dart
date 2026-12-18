import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/formatters.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../domain/schedule_engine.dart';
import 'dose_service.dart';
import 'native_alarms.dart';
import 'system_bridge.dart';

const actionTaken = 'taken';
const actionSnooze = 'snooze';
const actionPostpone = 'postpone';
const _categoryDose = 'dose';

/// Ponto de entrada para ações tocadas com o app fechado ou em segundo plano.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  // Isolate separado: inicializa formatação de datas (pt_BR) e fuso.
  await initializeDateFormatting('pt_BR');
  await NotificationService.instance.init(background: true);
  await NotificationService.instance.handleResponse(response);
}

class DosePayload {
  final int medId;
  final DateTime scheduledAt;
  const DosePayload(this.medId, this.scheduledAt);

  String encode() => jsonEncode({'t': 'dose', 'm': medId, 's': dtKey(scheduledAt)});

  /// Lembrete de teste (não pertence a nenhum remédio).
  bool get isTest => medId == testMedId;
  static const testMedId = -1;
  static final test = DosePayload(testMedId, DateTime(2000));

  static DosePayload? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      if (m['t'] == 'teste') return DosePayload(testMedId, DateTime.now());
      if (m['t'] != 'dose') return null;
      return DosePayload(m['m'] as int, parseDtKey(m['s'] as String));
    } catch (_) {
      return null;
    }
  }
}

class _Planned {
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final Medication med;
  final DosePayload payload;
  final Duration? timeout;
  _Planned(this.id, this.at, this.title, this.body, this.med, this.payload, {this.timeout});
}

class PermissionState {
  final bool notificationsEnabled;
  final bool exactAlarmsAllowed;
  const PermissionState(this.notificationsEnabled, this.exactAlarmsAllowed);
}

/// Notificações locais nativas, tratadas como alarme.
///
/// Garantias no Android:
/// * cada lembrete é agendado com `setAlarmClock` (modo despertador), que o
///   sistema não adia mesmo em economia de bateria / soneca;
/// * canal de som de ALARME (toca mesmo no silencioso), vibração longa e
///   prioridade máxima; opcionalmente abre a tela de alarme sobre a tela
///   bloqueada e mantém a notificação fixa até TOMEI/ADIAR;
/// * repetições automáticas enquanto não houver resposta;
/// * janela de 14 dias reprogramada ao abrir o app, ao voltar do segundo
///   plano, a cada alteração e a cada resposta na própria notificação;
/// * no Android, a entrega principal é do motor nativo (AlarmEngine): o
///   plano fica gravado no aparelho, cada dose dispara por receiver
///   próprio sem acordar o Flutter, tudo é rearmado ao ligar o aparelho,
///   atualizar o app ou mudar relógio/fuso/permissão — e as doses das
///   próximas 48 h têm uma reserva pelo plugin 60 s depois, cancelada
///   quando a entrega principal acontece (sem duplicar);
/// * um aviso de manutenção é agendado antes do fim da janela, caso o app
///   fique muitos dias sem ser aberto.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _tzName = 'America/Sao_Paulo';

  /// Último problema encontrado (exibido na tela "Garantia dos lembretes").
  String? lastError;

  /// Quantidade de lembretes agendados na última reprogramação.
  int lastScheduledCount = 0;
  DateTime? lastRescheduleAt;
  DateTime? nextReminderAt;

  /// Disparado quando uma ação da notificação alterou dados.
  final changes = StreamController<void>.broadcast();

  /// Disparado quando o usuário toca numa notificação de dose.
  final taps = StreamController<DosePayload>.broadcast();

  static final _vibration = Int64List.fromList([0, 900, 400, 900, 400, 900]);

  /// Som exclusivo dos lembretes de dose (res/raw/mr_lembrete.ogg).
  static const soundDose = 'mr_lembrete';

  /// Versão curta e suave do mesmo som, para avisos e resumo (res/raw/mr_aviso.ogg).
  static const soundAlert = 'mr_aviso';

  static const _mrDose = RawResourceAndroidNotificationSound(soundDose);

  // No Android o som é gravado no canal na criação e não muda mais. Por isso
  // os canais com o som do Meu Remédio têm ids novos (v3); os canais v2 (som
  // do aparelho) continuam para quem preferir o som padrão.
  static final _chAlarmMr = AndroidNotificationChannel(
    'dose_alarme_v3',
    'Doses (alarme, som Meu Remédio)',
    description: 'Lembretes de doses com o som exclusivo do Meu Remédio, no volume de alarme (toca mesmo no silencioso)',
    importance: Importance.max,
    sound: _mrDose,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    vibrationPattern: _vibration,
  );
  static final _chAlarmMrNoVib = AndroidNotificationChannel(
    'dose_alarme_sem_vibrar_v3',
    'Doses (alarme, som Meu Remédio, sem vibração)',
    description: 'Lembretes de doses com o som exclusivo do Meu Remédio, no volume de alarme, sem vibrar',
    importance: Importance.max,
    sound: _mrDose,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    enableVibration: false,
  );
  static final _chNormalMr = AndroidNotificationChannel(
    'dose_normal_v3',
    'Doses (som Meu Remédio)',
    description: 'Lembretes de doses com o som exclusivo do Meu Remédio, no volume de notificação',
    importance: Importance.max,
    sound: _mrDose,
    vibrationPattern: _vibration,
  );
  static final _chNormalMrNoVib = AndroidNotificationChannel(
    'dose_normal_sem_vibrar_v3',
    'Doses (som Meu Remédio, sem vibração)',
    description: 'Lembretes de doses com o som exclusivo do Meu Remédio, sem vibrar',
    importance: Importance.max,
    sound: _mrDose,
    enableVibration: false,
  );

  static AndroidNotificationChannel get _chAlarm => AndroidNotificationChannel(
    'dose_alarme_$_gen',
    'Doses (alarme)',
    description: 'Lembretes de doses com som de alarme, que toca mesmo no modo silencioso',
    importance: Importance.max,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    vibrationPattern: _vibration,
  );
  static AndroidNotificationChannel get _chAlarmNoVib => AndroidNotificationChannel(
    'dose_alarme_sem_vibrar_$_gen',
    'Doses (alarme, sem vibração)',
    description: 'Lembretes de doses com som de alarme, sem vibrar',
    importance: Importance.max,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    enableVibration: false,
  );
  static AndroidNotificationChannel get _chNormal => AndroidNotificationChannel(
    'dose_normal_$_gen',
    'Doses (som de notificação)',
    description: 'Lembretes de doses com o som de notificação do aparelho',
    importance: Importance.max,
    vibrationPattern: _vibration,
  );
  static AndroidNotificationChannel get _chNormalNoVib => AndroidNotificationChannel(
    'dose_normal_sem_vibrar_$_gen',
    'Doses (notificação, sem vibração)',
    description: 'Lembretes de doses sem vibrar',
    importance: Importance.max,
    enableVibration: false,
  );
  static AndroidNotificationChannel get _chSilent => AndroidNotificationChannel(
    'dose_discreto_$_gen',
    'Doses (discretas)',
    description: 'Lembretes sem som, para remédios marcados como discretos',
    importance: Importance.high,
    playSound: false,
    enableVibration: false,
  );
  // Avisos e resumo usam os mesmos canais de sempre (som do aparelho).
  static AndroidNotificationChannel get _chAlerts => AndroidNotificationChannel('avisos_$_gen', 'Avisos',
      description: 'Estoque baixo, vencimento, término de tratamento e manutenção dos lembretes',
      importance: Importance.high);
  static AndroidNotificationChannel get _chSummary => AndroidNotificationChannel('resumo_$_gen', 'Resumo diário',
      description: 'Resumo das doses do dia', importance: Importance.defaultImportance);

  /// Geração dos canais de sempre: v2 para quem nunca passou pela versão 122
  /// (ou limpou os dados depois dela); v4 para quem tinha dados dela, cujos
  /// canais v2 podem ter ficado presos num estado em que o celular não mostra
  /// nada com a tela bloqueada. Gravada no banco e nunca volta atrás.
  static String _gen = 'v2';

  /// Ids de todos os canais que a versão 122 e as seguintes podem ter deixado.
  static const _ids2e3 = [
    'dose_alarme_v2', 'dose_alarme_sem_vibrar_v2', 'dose_normal_v2', 'dose_normal_sem_vibrar_v2',
    'dose_discreto_v2', 'avisos_v2', 'resumo_v2',
    'dose_alarme_v3', 'dose_alarme_sem_vibrar_v3', 'dose_normal_v3', 'dose_normal_sem_vibrar_v3',
  ];

  static List<AndroidNotificationChannel> get _mrDoseChannels =>
      [_chAlarmMr, _chAlarmMrNoVib, _chNormalMr, _chNormalMrNoVib];
  static List<AndroidNotificationChannel> get _deviceDoseChannels =>
      [_chAlarm, _chAlarmNoVib, _chNormal, _chNormalNoVib];

  static const _oldChannels = [
    'doses_v1',
    'doses_novib_v1',
    'doses_silent_v1',
    'alerts_v1',
    'summary_v1',
    // Criados só pela versão 122; os avisos voltaram para os canais v2.
    'avisos_v3',
    'resumo_v3',
  ];

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  Future<void> init({bool background = false}) async {
    tzdata.initializeTimeZones();
    await refreshTimeZone();
    if (_ready) return;

    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        DarwinNotificationCategory(_categoryDose, actions: [
          DarwinNotificationAction.plain(actionTaken, 'TOMEI'),
          DarwinNotificationAction.plain(actionSnooze, 'LEMBRAR DEPOIS'),
          DarwinNotificationAction.plain(actionPostpone, 'ADIAR'),
        ]),
      ],
    );
    Future<void> doInit(String icon) => plugin.initialize(
          InitializationSettings(android: AndroidInitializationSettings(icon), iOS: darwin),
          onDidReceiveNotificationResponse: background ? null : handleResponse,
          onDidReceiveBackgroundNotificationResponse: background ? null : notificationTapBackground,
        );
    try {
      await doInit('ic_stat_pill');
    } catch (e) {
      lastError = 'Ícone de notificação indisponível ($e). Usando o ícone do app.';
      await doInit('@mipmap/ic_launcher');
    }
    final a = _android;
    if (a != null) {
      try {
        await _migrateFrom122(background: background);
      } catch (e) {
        lastError = 'Falha ao arrumar os lembretes da versão anterior: $e';
      }
      // Os canais de dose são recriados com o mesmo id a cada abertura: o
      // Android mantém os ajustes que o celular já tinha para eles.
      for (final ch in [..._deviceDoseChannels, _chSilent, _chAlerts, _chSummary]) {
        await a.createNotificationChannel(ch);
      }
      if (!background) await _deleteChannels(_oldChannels);
    }
    _ready = true;
  }

  String? _channelsMode;

  /// Limpeza única ao atualizar. Só roda em quem tem marca dos dados da
  /// versão 122 ou das seguintes (ajustes do som próprio ou da reflexão
  /// diária, ou canais do som próprio no celular). Nesses casos o celular
  /// pode ter ficado sem mostrar os lembretes com a tela bloqueada, e só
  /// limpar os dados do app resolvia. Aqui o app faz o mesmo sozinho, sem
  /// apagar remédios nem histórico: cancela os lembretes antigos (são
  /// refeitos a partir do banco logo em seguida), passa as doses para
  /// canais novos (v4, com os mesmos ajustes dos de sempre) e apaga os
  /// canais da 122. Quem não tem essas marcas (instalação nova ou dados
  /// limpos) fica exatamente como está, com os canais v2.
  Future<void> _migrateFrom122({required bool background}) async {
    final db = await AppDatabase.open();
    _gen = (await db.getRaw('canaisDose')) == 'v4' ? 'v4' : 'v2';
    if (background || await db.getRaw('migracao122') != null) return;
    final a = _android!;
    final marks = <String>[];
    for (final k in ['customSound', 'mrSound', 'dailyReflection']) {
      if (await db.getRaw(k) != null) marks.add(k);
    }
    try {
      final ids = {for (final c in await a.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) c.id};
      if (ids.any((id) => id.endsWith('_v3'))) marks.add('canais v3');
    } catch (_) {}
    if (marks.isEmpty) {
      await db.setRaw('migracao122', 'nada a fazer');
      debugPrint('MIGRACAO122 nada a fazer (sem dados da 122)');
      return;
    }
    await plugin.cancelAll();
    await NativeAlarms.cancelAll();
    await db.deleteRaw('customSound');
    await db.setRaw('mrSound', 'false');
    _gen = 'v4';
    await db.setRaw('canaisDose', 'v4');
    for (final ch in [..._deviceDoseChannels, _chSilent, _chAlerts, _chSummary]) {
      await a.createNotificationChannel(ch);
    }
    for (final id in _ids2e3) {
      try {
        await a.deleteNotificationChannel(id);
      } catch (_) {}
    }
    _channelsMode = null;
    await db.setRaw('migracao122', 'feita: ${marks.join(', ')}');
    debugPrint('MIGRACAO122 feita (${marks.join(', ')}); doses nos canais v4');
  }

  /// Garante os canais de dose em uso. Os canais de sempre (som do aparelho)
  /// nunca são apagados: apagar um canal faz o celular esquecer os ajustes
  /// que a pessoa ou o fabricante deram a ele, e o lembrete pode deixar de
  /// aparecer como antes. Os canais do som do Meu Remédio só existem enquanto
  /// essa opção estiver ligada.
  Future<void> _syncChannels(AppSettings s) async {
    final a = _android;
    if (a == null) return;
    final mode = s.customSound ? 'mr' : 'aparelho';
    if (_channelsMode == mode) return;
    for (final ch in _deviceDoseChannels) {
      await a.createNotificationChannel(ch);
    }
    if (s.customSound) {
      for (final ch in _mrDoseChannels) {
        await a.createNotificationChannel(ch);
      }
    } else {
      await _deleteChannels(_mrDoseChannels.map((c) => c.id).toList());
    }
    _channelsMode = mode;
  }

  /// Canal usado pelos lembretes de dose com os ajustes atuais.
  String doseChannelId(AppSettings s) => _channelFor(const Medication(profileId: 0, name: ''), s).id;

  /// Situação do canal dos lembretes no Android: null quando está tudo bem
  /// (ou fora do Android); senão, o motivo em poucas palavras.
  Future<String?> doseChannelProblem(AppSettings s) async {
    final a = _android;
    if (a == null) return null;
    try {
      await _syncChannels(s);
      final id = doseChannelId(s);
      final list = await a.getNotificationChannels() ?? const [];
      AndroidNotificationChannel? ch;
      for (final c in list) {
        if (c.id == id) ch = c;
      }
      if (ch == null) return null;
      if (ch.importance == Importance.none) return 'Os lembretes de dose estão desligados no Android.';
      if (ch.importance.value < Importance.high.value) {
        return 'Os lembretes de dose estão com prioridade baixa no Android e podem não aparecer na tela nem tocar.';
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteChannels(List<String> ids) async {
    final a = _android;
    if (a == null) return;
    var busy = <String>{};
    try {
      busy = {for (final n in await a.getActiveNotifications()) if (n.channelId != null) n.channelId!};
    } catch (_) {}
    for (final id in ids) {
      if (busy.contains(id)) continue;
      try {
        await a.deleteNotificationChannel(id);
      } catch (_) {}
    }
  }

  /// Toca uma prévia do som exclusivo dentro do app.
  Future<void> previewSound({bool alert = false, bool alarm = true}) =>
      SystemBridge.playSound(alert ? soundAlert : soundDose, alarm: alarm);

  /// Atualiza o fuso local. Retorna true se mudou.
  Future<bool> refreshTimeZone() async {
    String name;
    try {
      name = await FlutterTimezone.getLocalTimezone();
    } catch (_) {
      name = _tzName;
    }
    final changed = name != _tzName;
    try {
      tz.setLocalLocation(tz.getLocation(name));
      _tzName = name;
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }
    return changed;
  }

  /// Verifica se o app foi aberto pelo toque (ou tela cheia) numa notificação.
  Future<DosePayload?> launchPayload() async {
    final d = await plugin.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    final r = d.notificationResponse;
    if (r == null) return null;
    if (r.actionId != null && r.actionId!.isNotEmpty) return null;
    return DosePayload.decode(r.payload);
  }

  // ------------------------------------------------------------ permissões
  Future<PermissionState> permissionState() async {
    if (Platform.isAndroid) {
      final a = _android;
      final enabled = await a?.areNotificationsEnabled() ?? false;
      final exact = await a?.canScheduleExactNotifications() ?? true;
      return PermissionState(enabled, exact);
    }
    if (Platform.isIOS) {
      final opts = await _ios?.checkPermissions();
      return PermissionState(opts?.isEnabled ?? false, true);
    }
    return const PermissionState(false, false);
  }

  Future<void> requestPermissions() async {
    if (Platform.isAndroid) {
      await _android?.requestNotificationsPermission();
      final exact = await _android?.canScheduleExactNotifications() ?? true;
      if (!exact) await _android?.requestExactAlarmsPermission();
    } else if (Platform.isIOS) {
      await _ios?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }

  Future<void> requestExactAlarms() async => _android?.requestExactAlarmsPermission();

  // ------------------------------------------------------------- respostas
  Future<void> handleResponse(NotificationResponse r) async {
    final p = DosePayload.decode(r.payload);
    if (p == null) return;
    final action = r.actionId ?? '';
    if (action.isEmpty || p.isTest) {
      taps.add(p);
      return;
    }
    try {
      final db = await AppDatabase.open();
      final s = await db.loadSettings();
      if (action == actionTaken) {
        final (_, alert) = await DoseService.confirmTaken(db, p.medId, p.scheduledAt, source: 'notificacao');
        await cancelDose(p.medId, p.scheduledAt);
        if (alert != null) await showStockAlert(alert, s);
      } else if (action == actionSnooze || action == actionPostpone) {
        final min = action == actionSnooze ? s.snoozeMinutes : s.postponeMinutes;
        final until = await DoseService.snooze(db, p.medId, p.scheduledAt, min, source: 'notificacao');
        await cancelDose(p.medId, p.scheduledAt);
        final med = await db.medication(p.medId);
        if (med != null) await scheduleSnooze(med, p.scheduledAt, until, s);
      }
      // Cada resposta também renova a janela de lembretes futuros.
      await rescheduleAll();
    } catch (e) {
      lastError = 'Falha ao registrar pela notificação: $e';
    }
    if (!changes.isClosed) changes.add(null);
  }

  // ------------------------------------------------------------------ ids
  static int _key(int medId, DateTime scheduledAt) {
    final minutes = DateTime.utc(scheduledAt.year, scheduledAt.month, scheduledAt.day, scheduledAt.hour, scheduledAt.minute)
            .millisecondsSinceEpoch ~/
        60000;
    return ((medId * 1000003) ^ minutes) & 0x00FFFFFF;
  }

  /// Slots: 0 principal, 1-3 repetições, 4 adiamento, 5 aviso antecipado.
  static int doseId(int medId, DateTime scheduledAt, int slot) => _key(medId, scheduledAt) * 8 + slot;

  static const _summaryId = 1400000000;
  static const _maintenanceId = 1400000001;
  static const testId = 1399999998;
  static int _alertId(int medId, int kind) => 1500000000 + medId * 4 + kind; // 0 venc., 1 término, 2 estoque

  Future<void> cancelDose(int medId, DateTime scheduledAt) async {
    final ids = [for (var slot = 0; slot < 6; slot++) doseId(medId, scheduledAt, slot)];
    for (final id in ids) {
      await plugin.cancel(id);
    }
    // Também no motor nativo (com marcador, para uma entrega atrasada na
    // fila do celular não ressuscitar uma dose já respondida).
    await NativeAlarms.cancel(ids);
  }

  // ---------------------------------------------------------- detalhes
  AndroidNotificationChannel _channelFor(Medication med, AppSettings s) {
    if (med.silent) return _chSilent;
    if (s.customSound) {
      if (s.alarmSound) return s.vibration ? _chAlarmMr : _chAlarmMrNoVib;
      return s.vibration ? _chNormalMr : _chNormalMrNoVib;
    }
    if (s.alarmSound) return s.vibration ? _chAlarm : _chAlarmNoVib;
    return s.vibration ? _chNormal : _chNormalNoVib;
  }

  NotificationDetails _doseDetails(Medication med, AppSettings s, String body,
      {bool actions = true, Duration? timeout, bool advance = false}) {
    final ch = advance ? _chAlerts : _channelFor(med, s);
    final alarm = !advance && !med.silent;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        importance: ch.importance,
        priority: Priority.max,
        category: alarm && s.alarmSound ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.reminder,
        audioAttributesUsage: ch.audioAttributesUsage,
        // Só no som do Meu Remédio: repetidos aqui para o Android 7 (sem
        // canais) e para o caso de o sistema precisar recriar o canal. No som
        // do aparelho os detalhes ficam iguais aos de sempre.
        playSound: ch.sound != null ? ch.playSound : true,
        sound: ch.sound,
        enableVibration: ch.sound != null ? ch.enableVibration : true,
        vibrationPattern: ch.sound != null ? ch.vibrationPattern : null,
        fullScreenIntent: alarm && s.fullScreen,
        ongoing: alarm && s.persistent,
        autoCancel: !(alarm && s.persistent),
        timeoutAfter: timeout?.inMilliseconds,
        additionalFlags: alarm && s.insistent ? Int32List.fromList([4]) : null, // FLAG_INSISTENT
        visibility: s.privacyMode ? NotificationVisibility.private : NotificationVisibility.public,
        color: Color(med.color),
        styleInformation: BigTextStyleInformation(body),
        ticker: 'Hora do remédio',
        showWhen: true,
        actions: actions
            ? [
                AndroidNotificationAction(actionTaken, 'TOMEI', cancelNotification: true),
                AndroidNotificationAction(actionSnooze, 'EM ${s.snoozeMinutes} MIN', cancelNotification: true),
                AndroidNotificationAction(actionPostpone, 'ADIAR ${s.postponeMinutes} MIN', cancelNotification: true),
              ]
            : null,
      ),
      iOS: DarwinNotificationDetails(
        categoryIdentifier: actions ? _categoryDose : null,
        presentSound: !med.silent,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  (String, String) _texts(Medication med, DateTime scheduledAt, AppSettings s,
      {String kind = 'main', String? profileName}) {
    if (s.privacyMode) {
      final t = kind == 'repeat' ? 'Lembrete pendente' : 'Lembrete';
      return (t, 'Você tem um lembrete das ${fmtTime(scheduledAt)}. Toque para ver.');
    }
    final who = profileName == null ? '' : ' • $profileName';
    final title = switch (kind) {
      'repeat' => 'Ainda não registrado: ${med.displayName}',
      'snooze' => 'Hora do remédio (adiado)$who',
      'advance' => 'Daqui a pouco: ${med.displayName}',
      _ => 'Hora do remédio$who',
    };
    final lines = <String>[
      '${med.displayName} — ${med.doseDescription}',
      'Horário: ${fmtTime(scheduledAt)}',
      if (med.instructions != null && med.instructions!.trim().isNotEmpty) med.instructions!.trim(),
      if (med.foodNote != null && med.foodNote!.trim().isNotEmpty) med.foodNote!.trim(),
    ];
    return (title, lines.join('\n'));
  }

  bool _exact = true;

  /// Janela em que cada dose ganha também uma reserva pelo plugin, 60 s
  /// depois do horário: se o celular segurar a entrega principal com o app
  /// fechado, a reserva entrega com no máximo 1 minuto de atraso. Quando a
  /// principal entrega no horário, ela cancela a reserva (sem duplicar).
  static const backupWindow = Duration(hours: 48);
  static const backupDelay = Duration(seconds: 60);
  static const backupCap = 60;

  static bool backupWanted(DateTime at, DateTime now) =>
      at.isAfter(now) && !at.isAfter(now.add(backupWindow));

  /// Monta o lembrete do motor nativo a partir dos mesmos detalhes que o
  /// plugin usaria — canal, som, vibração, ações e tela cheia idênticos.
  Map<String, Object?> buildNativeEntry(int id, DateTime at, String title, String body,
      NotificationDetails details,
      {String? payload, bool alarm = true, bool repeatDaily = false}) {
    final a = details.android;
    final channelId = a?.channelId ?? '';
    final discreet = channelId.startsWith('dose_discreto');
    final vibration = discreet ? false : (a?.enableVibration ?? true);
    final pattern = a?.vibrationPattern ??
        (vibration && channelId.startsWith('dose_') ? _vibration : null);
    return {
      'id': id,
      'at': at.millisecondsSinceEpoch,
      'wall': [at.year, at.month, at.day, at.hour, at.minute, at.second],
      'armedAt': DateTime.now().millisecondsSinceEpoch,
      'title': title,
      'body': body,
      'payload': payload,
      'channelId': channelId,
      'channelName': a?.channelName ?? 'Lembretes',
      'channelDesc': a?.channelDescription,
      'importance': a?.importance.value ?? Importance.high.value,
      'priority': a?.priority.value ?? Priority.high.value,
      'category': a?.category?.name,
      'audioUsage': a?.audioAttributesUsage?.value ?? AudioAttributesUsage.notification.value,
      'soundName': a?.sound is RawResourceAndroidNotificationSound ? a!.sound!.sound : null,
      'playSound': discreet ? false : (a?.playSound ?? true),
      'vibration': vibration,
      'vibrationPattern': pattern?.toList(),
      'fullScreen': a?.fullScreenIntent ?? false,
      'ongoing': a?.ongoing ?? false,
      'autoCancel': a?.autoCancel ?? true,
      'timeoutMs': a?.timeoutAfter,
      'insistent': a?.additionalFlags?.contains(4) ?? false,
      'visibility': switch (a?.visibility) {
        NotificationVisibility.private => 0,
        NotificationVisibility.secret => -1,
        _ => 1,
      },
      // ignore: deprecated_member_use
      'color': a?.color?.value,
      'ticker': a?.ticker,
      'actions': [
        for (final action in a?.actions ?? const <AndroidNotificationAction>[])
          {'id': action.id, 'title': action.title},
      ],
      'alarmClock': alarm,
      'repeatDaily': repeatDaily,
    };
  }

  /// Reserva pelo plugin, 60 s depois (só doses próximas; ver [backupWindow]).
  Future<void> _pluginBackup(int id, DateTime at, String title, String body,
      NotificationDetails details, String? payload) async {
    if (!backupWanted(at, DateTime.now())) return;
    try {
      await plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(at.add(backupDelay), tz.local),
        details,
        androidScheduleMode:
            _exact ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } catch (_) {
      // Reserva é redundância: se ela falhar, o caminho principal segue.
    }
  }

  /// Agenda um lembrete. No Android, o caminho principal é o motor nativo
  /// (despertador para dose, exato para aviso), com reserva pelo plugin nas
  /// doses próximas. Se a ponte nativa não responder, usa o caminho antigo
  /// pelo plugin. Sem permissão de alarme exato, cai para o modo inexato e
  /// avisa — nunca perde o lembrete em silêncio.
  Future<bool> _zoned(int id, DateTime at, String title, String body, NotificationDetails details,
      {String? payload, DateTimeComponents? match, bool alarm = true}) async {
    if (Platform.isAndroid) {
      final r = await NativeAlarms.schedule(buildNativeEntry(id, at, title, body, details,
          payload: payload, alarm: alarm, repeatDaily: match == DateTimeComponents.time));
      if (r != null) {
        if (!r.exact) {
          _exact = false;
          lastError = 'O Android não liberou o alarme exato. Os avisos podem atrasar.';
        }
        if (alarm) await _pluginBackup(id, at, title, body, details, payload);
        return true;
      }
    }
    final when = tz.TZDateTime.from(at, tz.local);
    final mode = !_exact
        ? AndroidScheduleMode.inexactAllowWhileIdle
        : (alarm ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle);
    try {
      await plugin.zonedSchedule(id, title, body, when, details,
          androidScheduleMode: mode, payload: payload, matchDateTimeComponents: match);
      return true;
    } on PlatformException catch (e) {
      lastError = 'O Android recusou o alarme exato (${e.code}). Os avisos podem atrasar.';
      _exact = false;
      try {
        await plugin.zonedSchedule(id, title, body, when, details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: payload,
            matchDateTimeComponents: match);
        return true;
      } catch (e2) {
        lastError = 'Falha ao agendar lembrete: $e2';
        return false;
      }
    } catch (e) {
      lastError = 'Falha ao agendar lembrete: $e';
      return false;
    }
  }

  /// Mostra imediatamente o lembrete de uma dose cujo horário acabou de
  /// passar (ex.: remédio cadastrado para o minuto atual).
  Future<void> showDueNow(Medication med, DateTime scheduledAt, AppSettings s) async {
    final (title, body) = _texts(med, scheduledAt, s);
    await plugin.show(doseId(med.id!, scheduledAt, 0), title, body, _doseDetails(med, s, body),
        payload: DosePayload(med.id!, scheduledAt).encode());
  }

  /// Agenda um lembrete de teste completo (mesmo canal e modo das doses).
  Future<DateTime> scheduleTest(AppSettings s, {int minutes = 1}) async {
    final at = DateTime.now().add(Duration(minutes: minutes));
    final fake = Medication(id: 0, profileId: 0, name: 'Teste de lembrete', doseQty: 1, color: 0xFF0E7C66);
    final body = 'Se você está vendo isto com o app fechado, os lembretes estão funcionando.';
    await _zoned(testId, at, 'Teste: hora do remédio', body, _doseDetails(fake, s, body, actions: false),
        payload: jsonEncode({'t': 'teste'}));
    return at;
  }

  Future<void> scheduleSnooze(Medication med, DateTime scheduledAt, DateTime until, AppSettings s) async {
    final (title, body) = _texts(med, scheduledAt, s, kind: 'snooze');
    await _zoned(doseId(med.id!, scheduledAt, 4), until, title, body, _doseDetails(med, s, body),
        payload: DosePayload(med.id!, scheduledAt).encode());
  }

  Future<void> showStockAlert(StockAlert a, AppSettings s) async {
    final name = s.privacyMode ? 'um remédio' : a.med.displayName;
    final title = a.empty ? 'Estoque esgotado' : 'Estoque baixo';
    final body = a.empty
        ? 'O estoque de $name chegou a zero.'
        : 'Restam ${qtyUnit(a.balance, a.med.stockUnit)} de $name.';
    await plugin.show(_alertId(a.med.id!, 2), title, body, _alertDetails());
  }

  NotificationDetails _alertDetails() => NotificationDetails(
        android: AndroidNotificationDetails(_chAlerts.id, _chAlerts.name,
            channelDescription: _chAlerts.description,
            importance: Importance.high,
            priority: Priority.high,
            color: const Color(0xFF0E7C66)),
        iOS: const DarwinNotificationDetails(),
      );

  Future<void> showTest() async {
    await plugin.show(
      1399999999,
      'Notificações funcionando',
      'Este é um teste imediato. Faça também o teste com o app fechado.',
      _alertDetails(),
    );
  }

  /// Teste imediato com diagnóstico: posta um aviso no mesmo canal das
  /// doses, confere se o Android realmente o mostrou e, se não, diz por quê.
  Future<NotifTestResult> runTest(AppSettings s) async {
    if (!Platform.isAndroid) {
      await showTest();
      return const NotifTestResult(true, 'Aviso de teste enviado.', [], '', NotifFix.none);
    }
    const testId = 1399999999;
    final chId = doseChannelId(s);
    try {
      await _syncChannels(s);
    } catch (_) {}
    final d = await SystemBridge.notifDiag();
    String? pluginError;
    try {
      await plugin.cancel(testId);
      await plugin.show(
        testId,
        'Teste do Meu Remédio',
        'Se você vê este aviso, os lembretes de dose chegam neste celular.',
        NotificationDetails(
          android: AndroidNotificationDetails(chId, 'Doses',
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.reminder,
              color: const Color(0xFF0E7C66),
              autoCancel: true),
        ),
      );
    } catch (e) {
      pluginError = '$e';
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    var after = await SystemBridge.notifDiag();
    final shown = _activeHas(after, testId);
    var nativeResult = '';
    var nativeShown = false;
    if (!shown) {
      nativeResult = await SystemBridge.postNativeTest(chId);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      after = await SystemBridge.notifDiag();
      nativeShown = _activeHas(after, 1399999997);
    }

    // Motivos que o próprio Android informa.
    final reasons = <String>[];
    var fix = NotifFix.none;
    void add(String r, NotifFix f) {
      reasons.add(r);
      if (fix == NotifFix.none) fix = f;
    }

    final chans = (d['channels'] as Map?) ?? const {};
    final imp = chans[chId] as int?;
    if (d['enabled'] == false || d['permission'] == false) {
      add('As notificações do Meu Remédio estão desligadas no Android.', NotifFix.appNotifications);
    }
    if (d['paused'] == true) add('As notificações do app estão pausadas.', NotifFix.appDetails);
    if (imp != null && imp == 0) {
      add('A categoria dos lembretes de dose está desligada.', NotifFix.channel);
    } else if (imp != null && imp < 3) {
      add('A categoria dos lembretes de dose está em prioridade baixa, sem som nem pop-up.', NotifFix.channel);
    }
    final filter = d['filter'] as int?;
    if (filter != null && filter > 1) {
      add('O Não perturbe está ligado e esconde os avisos.', NotifFix.dnd);
    }
    if (d['bgRestricted'] == true) {
      add('O Android está limitando o Meu Remédio em segundo plano.', NotifFix.battery);
    }
    final bucket = d['bucket'] as int?;
    if (bucket != null && bucket >= 45) {
      add('O Android pôs o Meu Remédio entre os apps restritos.', NotifFix.battery);
    }
    final lockVis = ((d['lockVis'] as Map?) ?? const {})[chId] as int?;
    if (lockVis == -1) {
      add('A categoria dos lembretes está escondida na tela de bloqueio.', NotifFix.channel);
    }
    if (d['lockShow'] == 0) {
      add('O celular não mostra notificações na tela de bloqueio.', NotifFix.appNotifications);
    }
    if (s.fullScreen && d['fullScreen'] == false) {
      add('A tela de alarme sobre o bloqueio não está permitida.', NotifFix.fullScreen);
    }
    if (pluginError != null) reasons.add('Erro ao montar o aviso: $pluginError');

    final tech = 'Android ${d['sdk']} · ${d['maker']} · notificações ${_yn(d['enabled'])}'
        '${d.containsKey('permission') ? ' · permissão ${_yn(d['permission'])}' : ''}'
        ' · pausa ${_yn(d['paused'])} · não perturbe $filter · canal $chId=$imp'
        ' · bloqueio $lockVis/${d['lockShow']} · tela cheia ${_yn(d['fullScreen'])}'
        ' · segundo plano limitado ${_yn(d['bgRestricted'])} · grupo $bucket'
        ' · app ${shown ? 'mostrou' : 'não mostrou'}'
        '${shown ? '' : ' · sistema ${nativeShown ? 'mostrou' : 'não mostrou'} ($nativeResult)'}'
        '${pluginError == null ? '' : ' · erro $pluginError'}';

    String msg;
    if (shown) {
      msg = 'O Android mostrou o aviso de teste agora. Se ele não apareceu na tela, puxe a barra de notificações: deve estar lá.';
    } else if (nativeShown) {
      msg = 'O aviso montado direto pelo Android apareceu, mas o do app não. O problema está no app, não no celular.';
    } else if (reasons.isNotEmpty) {
      msg = 'O Android não mostrou o aviso.';
    } else {
      msg = 'O Android recebeu o aviso e não mostrou, sem dar motivo. Isso costuma ser um bloqueio do próprio sistema do fabricante.';
      fix = NotifFix.appDetails;
    }
    final ok = shown && reasons.isEmpty;
    if (!ok) lastError = '$msg ${reasons.join(' ')}'.trim();
    return NotifTestResult(shown, msg, reasons, tech, fix);
  }

  static bool _activeHas(Map<String, dynamic> d, int id) =>
      ((d['active'] as List?) ?? const []).contains(id);
  static String _yn(Object? v) => v == null ? '?' : (v == true ? 'sim' : 'não');

  Future<List<PendingNotificationRequest>> pending() => plugin.pendingNotificationRequests();

  /// Cancela tudo (plano nativo, reservas e avisos na tela) — apagar dados.
  Future<void> cancelAll() async {
    await plugin.cancelAll();
    await NativeAlarms.cancelAll();
  }

  // ---------------------------------------------------------- reagendamento
  bool _busy = false;
  bool _again = false;
  final _signatures = <int, String>{};
  String _lastSettingsSig = '';

  /// Recalcula todos os lembretes a partir do banco de dados.
  Future<void> rescheduleAll() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _rescheduleOnce();
      } while (_again);
    } finally {
      _busy = false;
    }
  }

  Future<void> _rescheduleOnce() async {
    final db = await AppDatabase.open();
    final s = await db.loadSettings();
    if (Platform.isAndroid) {
      _exact = await _android?.canScheduleExactNotifications() ?? true;
      await _syncChannels(s);
    }
    final profiles = await db.profiles();
    // Só os remédios de exemplo do perfil de demonstração ficam sem alarme.
    // Qualquer remédio cadastrado pela pessoa toca, em qualquer perfil.
    final demoId = await db.demoProfileId();
    final allMeds = await db.allMedications();
    final meds = allMeds
        .where((m) => m.status == MedStatus.active && !(m.profileId == demoId && m.name.endsWith('(exemplo)')))
        .toList();
    final names = {for (final p in profiles) p.id!: p.name};
    final multi = profiles.length > 1;
    final schedules = await db.allSchedules();
    final now = DateTime.now();
    final windowDays = Platform.isIOS ? 2 : 14;
    final repeatDays = Platform.isIOS ? 1 : 3;
    final cap = Platform.isIOS ? 56 : 420;
    final from = now.subtract(const Duration(days: 1));
    final to = DateTime(now.year, now.month, now.day + windowDays + 1);
    final repeatLimit = DateTime(now.year, now.month, now.day + repeatDays + 1);
    final records = {
      for (final r in await db.allRecordsBetween(from, to)) '${r.medicationId}|${r.scheduledAt}': r,
    };
    final repeats = s.maxRepeats.clamp(0, 3);
    final repeatGap = Duration(minutes: s.repeatEveryMinutes);

    final planned = <_Planned>[];
    for (final med in meds.where((m) => !m.isPrn)) {
      final who = multi ? names[med.profileId] : null;
      final occ = ScheduleEngine.occurrencesBetween(schedules[med.id] ?? const [], from, to);
      for (final t in occ) {
        final rec = records['${med.id}|${dtKey(t)}'];
        final payload = DosePayload(med.id!, t);
        if (rec != null) {
          if (rec.status == RecordStatus.snoozed && rec.snoozedUntil != null) {
            final until = parseDtKey(rec.snoozedUntil!);
            final snoozeRepeats = repeats > 0 && until.isBefore(repeatLimit);
            if (until.isAfter(now)) {
              final (title, body) = _texts(med, t, s, kind: 'snooze', profileName: who);
              planned.add(_Planned(doseId(med.id!, t, 4), until, title, body, med, payload,
                  timeout: snoozeRepeats ? repeatGap : null));
            }
            // Adiada e ainda sem resposta: continua lembrando depois do novo horário.
            if (snoozeRepeats) {
              for (var k = 1; k <= repeats; k++) {
                final rt = until.add(repeatGap * k);
                if (rt.isAfter(now)) {
                  final (title, body) = _texts(med, t, s, kind: 'repeat', profileName: who);
                  planned.add(_Planned(doseId(med.id!, t, k), rt, title, body, med, payload,
                      timeout: k < repeats ? repeatGap : null));
                }
              }
            }
          }
          continue;
        }
        if (s.advanceMinutes > 0) {
          final a = t.subtract(Duration(minutes: s.advanceMinutes));
          if (a.isAfter(now)) {
            final (title, body) = _texts(med, t, s, kind: 'advance', profileName: who);
            planned.add(_Planned(doseId(med.id!, t, 5), a, title, body, med, payload, timeout: Duration(minutes: s.advanceMinutes)));
          }
        }
        final withRepeats = repeats > 0 && t.isBefore(repeatLimit);
        if (t.isAfter(now)) {
          final (title, body) = _texts(med, t, s, profileName: who);
          // Some quando a repetição chegar, para não acumular notificações.
          planned.add(_Planned(doseId(med.id!, t, 0), t, title, body, med, payload, timeout: withRepeats ? repeatGap : null));
        }
        if (withRepeats) {
          for (var k = 1; k <= repeats; k++) {
            final rt = t.add(repeatGap * k);
            if (rt.isAfter(now)) {
              final (title, body) = _texts(med, t, s, kind: 'repeat', profileName: who);
              planned.add(_Planned(doseId(med.id!, t, k), rt, title, body, med, payload, timeout: k < repeats ? repeatGap : null));
            }
          }
        }
      }
    }
    planned.sort((a, b) => a.at.compareTo(b.at));

    // Uma resposta pode ter chegado (pela notificação, em outro isolate)
    // enquanto o plano era montado: relê os registros e tira essas doses.
    final fresh = {
      for (final r in await db.allRecordsBetween(from, to))
        if (r.status != RecordStatus.snoozed) '${r.medicationId}|${r.scheduledAt}',
    };
    planned.removeWhere((p) => fresh.contains('${p.payload.medId}|${dtKey(p.payload.scheduledAt)}'));

    final plan = planned.take(cap).toList();
    var ok = 0;
    DateTime? last;
    var nativeDone = false;

    if (Platform.isAndroid) {
      // Caminho principal: o plano inteiro vai para o motor nativo numa
      // chamada só — ele grava, rearma todos (conserta alarme derrubado
      // pelo celular) e cancela os que saíram do plano.
      final entries = [
        for (final p in plan)
          buildNativeEntry(
            p.id,
            p.at,
            p.title,
            p.body,
            _doseDetails(p.med, s, p.body,
                timeout: p.timeout, advance: p.id % 8 == 5, actions: p.id % 8 != 5),
            payload: p.payload.encode(),
            alarm: p.id % 8 != 5,
          ),
      ];
      final r = await NativeAlarms.sync(entries);
      if (r != null) {
        nativeDone = true;
        ok = r.armed;
        last = plan.isEmpty ? null : plan.last.at;
        if (!r.exact) {
          _exact = false;
          lastError = 'O Android não liberou o alarme exato. Os avisos podem atrasar.';
        }
        // Reserva pelo plugin só para as doses próximas (60 s depois).
        final backups = plan
            .where((p) => p.id % 8 != 5 && backupWanted(p.at, now))
            .take(backupCap)
            .toList();
        final backupIds = {for (final p in backups) p.id};
        // Limpa pendências do plugin que não são reserva nem teste: plano
        // da versão anterior, resumo/manutenção/avisos (agora nativos).
        // Aviso já na tela nunca é apagado: só a reserva dele é cancelada.
        var shownIds = <int>{};
        try {
          shownIds = {for (final n in await _android?.getActiveNotifications() ?? const []) n.id};
        } catch (_) {}
        final pendingIds = <int>{};
        for (final req in await plugin.pendingNotificationRequests()) {
          pendingIds.add(req.id);
          if (req.id == testId || backupIds.contains(req.id)) continue;
          if (shownIds.contains(req.id)) {
            await NativeAlarms.cancel([req.id]);
          } else {
            await plugin.cancel(req.id);
          }
        }
        final settingsSig = s.notificationSignature;
        if (settingsSig != _lastSettingsSig) _signatures.clear();
        _lastSettingsSig = settingsSig;
        for (final p in backups) {
          // Reserva já agendada igual não é refeita a cada volta ao app.
          final sig = 'reserva|${p.at.millisecondsSinceEpoch}|${p.title}|${p.body}|${p.timeout?.inMinutes}';
          if (pendingIds.contains(p.id) && _signatures[p.id] == sig) continue;
          _signatures[p.id] = sig;
          await _pluginBackup(
            p.id,
            p.at,
            p.title,
            p.body,
            _doseDetails(p.med, s, p.body, timeout: p.timeout),
            p.payload.encode(),
          );
        }
      }
    }

    if (!nativeDone) {
      // iOS (ou ponte nativa indisponível): sincroniza pelo plugin, como
      // antes — cancela só o que saiu do plano e reagenda só o que mudou.
      // Resumo, manutenção e avisos de remédios ativos não são cancelados
      // aqui: são regravados logo abaixo.
      final planIds = {for (final p in plan) p.id};
      final activeIds = {for (final m in meds) m.id!};
      bool keep(int id) {
        if (id == testId) return true;
        if (id == _maintenanceId) return planned.length > 3;
        if (id == _summaryId) return s.dailySummary;
        if (id >= 1500000000) return activeIds.contains((id - 1500000000) ~/ 4);
        return false;
      }

      final pendingNow = await plugin.pendingNotificationRequests();
      final pendingIds = <int>{};
      for (final r in pendingNow) {
        pendingIds.add(r.id);
        if (!planIds.contains(r.id) && !keep(r.id)) await plugin.cancel(r.id);
      }
      final settingsSig = s.notificationSignature;
      if (settingsSig != _lastSettingsSig) _signatures.clear();
      _lastSettingsSig = settingsSig;
      for (final p in plan) {
        final adv = p.id % 8 == 5;
        final sig = '${p.at.millisecondsSinceEpoch}|${p.title}|${p.body}|${p.med.color}|${p.med.silent}|${p.timeout?.inMinutes}';
        if (pendingIds.contains(p.id) && _signatures[p.id] == sig) {
          ok++;
          last = p.at;
          continue;
        }
        _signatures[p.id] = sig;
        final done = await _zoned(
          p.id,
          p.at,
          p.title,
          p.body,
          _doseDetails(p.med, s, p.body, timeout: p.timeout, advance: adv, actions: !adv),
          payload: p.payload.encode(),
          alarm: !adv,
        );
        if (done) {
          ok++;
          last = p.at;
        }
      }
    }
    lastScheduledCount = ok;
    lastRescheduleAt = DateTime.now();
    nextReminderAt = planned.where((p) => p.id % 8 == 0).map((p) => p.at).firstOrNull;

    // Avisos fora do plano de doses que devem continuar existindo; os
    // demais são cancelados no motor nativo no fim (ex.: resumo desligado).
    final desiredAlerts = <int>{};

    // Manutenção: se o app não for aberto até perto do fim da janela, avisa.
    if (last != null && planned.length > 3) {
      var at = last.subtract(const Duration(days: 1));
      at = DateTime(at.year, at.month, at.day, 9, 30);
      if (at.isAfter(now.add(const Duration(hours: 12)))) {
        desiredAlerts.add(_maintenanceId);
        await _zoned(
          _maintenanceId,
          at,
          'Abra o Meu Remédio',
          'Toque para renovar os lembretes dos próximos dias. Sem isso, eles param em breve.',
          _alertDetails(),
          alarm: false,
        );
      }
    }

    // Avisos de vencimento e de término de tratamento (09:00 local).
    for (final med in meds) {
      if (med.expiryDate != null) {
        final exp = parseDateKey(med.expiryDate!);
        final at = DateTime(exp.year, exp.month, exp.day - 7, 9);
        if (at.isAfter(now)) {
          final name = s.privacyMode ? 'Um remédio' : med.displayName;
          desiredAlerts.add(_alertId(med.id!, 0));
          await _zoned(_alertId(med.id!, 0), at, 'Remédio perto do vencimento',
              '$name vence em ${fmtDate(exp)}. Confira a embalagem.', _alertDetails(),
              alarm: false);
        }
      }
      final list = schedules[med.id] ?? const <Schedule>[];
      final current = list.where((x) => x.effectiveTo == null).toList();
      if (current.isNotEmpty && current.last.endDate != null) {
        final end = parseDateKey(current.last.endDate!);
        final at = DateTime(end.year, end.month, end.day - 2, 9);
        if (at.isAfter(now)) {
          final name = s.privacyMode ? 'Um tratamento' : 'O tratamento com ${med.displayName}';
          desiredAlerts.add(_alertId(med.id!, 1));
          await _zoned(_alertId(med.id!, 1), at, 'Tratamento terminando',
              '$name termina em ${fmtDate(end)}.', _alertDetails(),
              alarm: false);
        }
      }
    }

    if (s.dailySummary) {
      final (h, m) = parseHm(s.dailySummaryTime);
      var at = DateTime(now.year, now.month, now.day, h, m);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      desiredAlerts.add(_summaryId);
      await _zoned(
        _summaryId,
        at,
        'Resumo do dia',
        'Toque para ver os remédios programados para hoje.',
        NotificationDetails(
          android: AndroidNotificationDetails(_chSummary.id, _chSummary.name,
              channelDescription: _chSummary.description, color: const Color(0xFF0E7C66)),
          iOS: const DarwinNotificationDetails(),
        ),
        match: DateTimeComponents.time,
        alarm: false,
      );
    }

    if (Platform.isAndroid) {
      final stale = <int>[
        _summaryId,
        _maintenanceId,
        for (final m in allMeds) ...[_alertId(m.id!, 0), _alertId(m.id!, 1)],
      ].where((id) => !desiredAlerts.contains(id)).toList();
      if (stale.isNotEmpty) await NativeAlarms.cancel(stale);
    }
  }
}

/// O ajuste que resolve o problema achado no teste de notificação.
enum NotifFix { none, appNotifications, channel, dnd, battery, appDetails, fullScreen }

/// Resultado do "Testar agora".
class NotifTestResult {
  const NotifTestResult(this.shown, this.message, this.reasons, this.technical, this.fix);

  /// Se o Android realmente mostrou o aviso do app.
  final bool shown;
  final String message;
  final List<String> reasons;

  /// Linha técnica para mandar num print.
  final String technical;
  final NotifFix fix;
}

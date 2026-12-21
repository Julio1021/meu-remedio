import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Um gole registrado.
class WaterSip {
  final DateTime at;
  final int ml;
  const WaterSip(this.at, this.ml);

  List<int> toJson() => [at.millisecondsSinceEpoch, ml];
  static WaterSip fromJson(List<dynamic> j) =>
      WaterSip(DateTime.fromMillisecondsSinceEpoch((j[0] as num).toInt()), (j[1] as num).toInt());
}

/// Ajustes da água (guardados à parte, fora do banco dos remédios).
class WaterSettings {
  final bool reminders;
  final int goalMl;
  final int cupMl;
  final int startMin;
  final int endMin;
  final int intervalMin;
  final bool showOnHome;

  const WaterSettings({
    this.reminders = false,
    this.goalMl = 2000,
    this.cupMl = 250,
    this.startMin = 8 * 60,
    this.endMin = 22 * 60,
    this.intervalMin = 60,
    this.showOnHome = true,
  });

  WaterSettings copyWith({
    bool? reminders,
    int? goalMl,
    int? cupMl,
    int? startMin,
    int? endMin,
    int? intervalMin,
    bool? showOnHome,
  }) =>
      WaterSettings(
        reminders: reminders ?? this.reminders,
        goalMl: goalMl ?? this.goalMl,
        cupMl: cupMl ?? this.cupMl,
        startMin: startMin ?? this.startMin,
        endMin: endMin ?? this.endMin,
        intervalMin: intervalMin ?? this.intervalMin,
        showOnHome: showOnHome ?? this.showOnHome,
      );

  Map<String, dynamic> toJson() => {
        'reminders': reminders,
        'goal': goalMl,
        'cup': cupMl,
        'start': startMin,
        'end': endMin,
        'interval': intervalMin,
        'home': showOnHome,
      };

  static WaterSettings fromJson(Map<String, dynamic> j) {
    const d = WaterSettings();
    int i(String k, int def, int lo, int hi) => ((j[k] as num?)?.toInt() ?? def).clamp(lo, hi);
    return WaterSettings(
      reminders: j['reminders'] as bool? ?? d.reminders,
      goalMl: i('goal', d.goalMl, 500, 6000),
      cupMl: i('cup', d.cupMl, 50, 1500),
      startMin: i('start', d.startMin, 0, 1439),
      endMin: i('end', d.endMin, 0, 1439),
      intervalMin: i('interval', d.intervalMin, 15, 240),
      showOnHome: j['home'] as bool? ?? d.showOnHome,
    );
  }
}

/// Nível conquistado pelo total de dias com a meta batida (nunca diminui).
class WaterLevel {
  final String name;
  final int fromDays;
  final String emoji;
  const WaterLevel(this.name, this.fromDays, this.emoji);

  static const all = [
    WaterLevel('Gota', 0, '💧'),
    WaterLevel('Fonte', 3, '⛲'),
    WaterLevel('Riacho', 7, '🏞️'),
    WaterLevel('Rio', 15, '🌊'),
    WaterLevel('Cachoeira', 30, '💦'),
    WaterLevel('Oceano', 60, '🐋'),
  ];

  static WaterLevel of(int days) => all.lastWhere((l) => days >= l.fromDays);

  static WaterLevel? next(int days) {
    for (final l in all) {
      if (l.fromDays > days) return l;
    }
    return null;
  }
}

String waterDayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Formata mililitros ("750 ml", "1,5 L" no modo curto).
String fmtMl(int ml, {bool short = false}) {
  if (short && ml >= 1000) {
    final l = ml / 1000;
    final s = l == l.roundToDouble() ? l.toStringAsFixed(0) : l.toStringAsFixed(l * 10 == (l * 10).roundToDouble() ? 1 : 2);
    return '${s.replaceAll('.', ',')} L';
  }
  if (ml >= 1000) {
    final s = ml.toString();
    return '${s.substring(0, s.length - 3)}.${s.substring(s.length - 3)} ml';
  }
  return '$ml ml';
}

/// Água do dia: metas, goles, sequência e lembretes.
///
/// Fica totalmente separada dos remédios: dados num arquivo próprio
/// (agua.json) e lembretes pelo módulo nativo próprio (AguaLembretes.kt),
/// com canal, alarme e id de notificação exclusivos.
class WaterStore extends ChangeNotifier with WidgetsBindingObserver {
  WaterStore._();
  static final instance = WaterStore._();

  static const _ch = MethodChannel('meu_remedio/agua');

  WaterSettings settings = const WaterSettings();
  final Map<String, List<WaterSip>> _days = {};
  bool ready = false;
  File? _file;
  bool _memoryOnly = false;
  bool _observing = false;

  /// Disparado ao bater a meta do dia por um registro feito no app.
  final goalReached = StreamController<void>.broadcast();

  /// Pedido para abrir a tela da água (toque na notificação).
  VoidCallback? onOpenRequest;
  bool _openPending = false;

  bool get _native => !_memoryOnly && Platform.isAndroid;

  // ------------------------------------------------------------ início

  Future<void> init() async {
    if (ready) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/agua.json');
      await _load();
    } catch (_) {
      _memoryOnly = true;
    }
    ready = true;
    if (!_memoryOnly) {
      _ch.setMethodCallHandler(_onNative);
      if (!_observing) {
        WidgetsBinding.instance.addObserver(this);
        _observing = true;
      }
      await _drainNative();
      await _pushNative();
      if (_native) {
        try {
          if (await _ch.invokeMethod<bool>('abrirPendente') == true) _requestOpen();
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  /// Para os prints automáticos: só memória, sem arquivo nem Android.
  @visibleForTesting
  void useMemory({WaterSettings? settings, Map<String, List<WaterSip>>? days}) {
    _memoryOnly = true;
    ready = true;
    if (settings != null) this.settings = settings;
    _days
      ..clear()
      ..addAll(days ?? const {});
    notifyListeners();
  }

  Future<void> _load() async {
    final f = _file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      settings = WaterSettings.fromJson((j['settings'] as Map?)?.cast<String, dynamic>() ?? const {});
      final days = (j['days'] as Map?) ?? const {};
      _days.clear();
      for (final e in days.entries) {
        _days['${e.key}'] = [for (final s in (e.value as List)) WaterSip.fromJson(s as List)];
      }
    } catch (_) {
      // Arquivo danificado: começa de novo sem travar o app.
    }
  }

  Future<void> _save() async {
    final f = _file;
    if (f == null || _memoryOnly) return;
    // Guarda até 400 dias.
    final keys = _days.keys.toList()..sort();
    while (keys.length > 400) {
      _days.remove(keys.removeAt(0));
    }
    final data = jsonEncode({
      'v': 1,
      'settings': settings.toJson(),
      'days': {for (final e in _days.entries) e.key: [for (final s in e.value) s.toJson()]},
    });
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(data, flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      () async {
        await _drainNative();
        await _pushNative();
        notifyListeners();
      }();
    }
  }

  Future<dynamic> _onNative(MethodCall call) async {
    switch (call.method) {
      case 'mudou':
        await _drainNative();
        await _pushNative();
        notifyListeners();
      case 'abrir':
        _requestOpen();
    }
    return null;
  }

  void _requestOpen() {
    final cb = onOpenRequest;
    if (cb != null) {
      cb();
    } else {
      _openPending = true;
    }
  }

  /// Entrega um pedido de abertura que chegou antes da tela principal.
  bool takeOpenRequest() {
    final p = _openPending;
    _openPending = false;
    return p;
  }

  /// Grava os goles tocados na notificação com o app fechado.
  Future<void> _drainNative() async {
    if (!_native) return;
    try {
      final list = await _ch.invokeMethod<List<dynamic>>('drenar') ?? const [];
      if (list.isEmpty) return;
      for (final e in list) {
        final l = e as List;
        final at = DateTime.fromMillisecondsSinceEpoch((l[0] as num).toInt());
        final ml = (l[1] as num).toInt();
        if (ml < 0) {
          // "Desfazer" tocado no widget: tira o último gole daquele dia
          // (de preferência o de mesma quantidade).
          final day = _days[waterDayKey(at)];
          if (day == null || day.isEmpty) continue;
          final i = day.lastIndexWhere((x) => x.ml == -ml && !x.at.isAfter(at));
          day.removeAt(i >= 0 ? i : day.length - 1);
          if (day.isEmpty) _days.remove(waterDayKey(at));
          continue;
        }
        (_days[waterDayKey(at)] ??= []).add(WaterSip(at, ml));
      }
      for (final v in _days.values) {
        v.sort((a, b) => a.at.compareTo(b.at));
      }
      await _save();
    } catch (_) {}
  }

  /// Envia ao Android o que o lembrete precisa saber e rearma o próximo.
  Future<void> _pushNative() async {
    if (!_native) return;
    final now = DateTime.now();
    final today = todayTotal;
    final lastSip = _days[waterDayKey(now)]?.lastOrNull;
    final last = lastSip?.at;
    try {
      await _ch.invokeMethod('estado', {
        'on': settings.reminders,
        'meta': settings.goalMl,
        'copo': settings.cupMl,
        'ini': settings.startMin,
        'fim': settings.endMin,
        'intervalo': settings.intervalMin,
        'dia': waterDayKey(now),
        'base': today,
        'ultimo': last?.millisecondsSinceEpoch ?? 0,
        'seq': streakBefore(now),
        'ultimoMl': lastSip?.ml ?? 0,
      });
    } catch (_) {}
  }

  // ------------------------------------------------------------ leitura

  List<WaterSip> sipsOn(DateTime day) => List.unmodifiable(_days[waterDayKey(day)] ?? const []);

  int totalOn(DateTime day) => (_days[waterDayKey(day)] ?? const <WaterSip>[]).fold(0, (a, s) => a + s.ml);

  int get todayTotal => totalOn(DateTime.now());

  double get todayFraction => settings.goalMl <= 0 ? 0 : math.min(1, todayTotal / settings.goalMl);

  bool hitOn(DateTime day) => totalOn(day) >= settings.goalMl;

  /// Dias seguidos com a meta batida antes de [day] (até a véspera).
  int streakBefore(DateTime day) {
    var n = 0;
    var d = DateTime(day.year, day.month, day.day - 1);
    while (hitOn(d) && n < 3650) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  /// Sequência atual: dias seguidos até hoje (hoje conta se já bateu).
  int get streak {
    final now = DateTime.now();
    return streakBefore(now) + (hitOn(now) ? 1 : 0);
  }

  int get bestStreak {
    final keys = _days.keys.toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final k in keys) {
      final p = k.split('-').map(int.parse).toList();
      final d = DateTime(p[0], p[1], p[2]);
      if (!hitOn(d)) {
        run = 0;
        prev = d;
        continue;
      }
      run = (prev != null && DateTime(prev.year, prev.month, prev.day + 1) == d && run > 0) ? run + 1 : 1;
      best = math.max(best, run);
      prev = d;
    }
    return best;
  }

  /// Total de dias em que a meta foi batida.
  int get goalDays {
    var n = 0;
    for (final k in _days.keys) {
      final p = k.split('-').map(int.parse).toList();
      if (hitOn(DateTime(p[0], p[1], p[2]))) n++;
    }
    return n;
  }

  // ------------------------------------------------------------ escrita

  Future<void> addSip(int ml, {DateTime? at}) async {
    if (ml <= 0) return;
    final when = at ?? DateTime.now();
    final before = todayTotal;
    (_days[waterDayKey(when)] ??= []).add(WaterSip(when, ml));
    _days[waterDayKey(when)]!.sort((a, b) => a.at.compareTo(b.at));
    notifyListeners();
    if (before < settings.goalMl && todayTotal >= settings.goalMl) goalReached.add(null);
    await _save();
    await _pushNative();
  }

  Future<void> removeSip(WaterSip sip) async {
    final list = _days[waterDayKey(sip.at)];
    if (list == null) return;
    list.remove(sip);
    if (list.isEmpty) _days.remove(waterDayKey(sip.at));
    notifyListeners();
    await _save();
    await _pushNative();
  }

  Future<void> undoLast() async {
    final list = _days[waterDayKey(DateTime.now())];
    if (list == null || list.isEmpty) return;
    await removeSip(list.last);
  }

  Future<void> updateSettings(WaterSettings s) async {
    settings = s;
    notifyListeners();
    await _save();
    await _pushNative();
  }

  /// Mostra agora um lembrete de exemplo (com os botões de verdade).
  Future<void> testReminder() async {
    if (!_native) return;
    try {
      await _ch.invokeMethod('testar');
    } catch (_) {}
  }

  /// Pede ao Android para colocar o widget da água na tela inicial.
  /// Devolve false se o launcher não aceitar o pedido.
  Future<bool> pinWidget() async {
    if (!_native) return false;
    try {
      return await _ch.invokeMethod<bool>('fixarWidget') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Quantos widgets da água estão na tela inicial.
  Future<int> widgetCount() async {
    if (!_native) return 0;
    try {
      return await _ch.invokeMethod<int>('widgets') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Se as notificações de água estão liberadas no Android.
  Future<bool> channelAllowed() async {
    if (!_native) return true;
    try {
      return await _ch.invokeMethod<bool>('canalAtivo') ?? true;
    } catch (_) {
      return true;
    }
  }
}

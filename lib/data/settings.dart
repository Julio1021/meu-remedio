import 'package:flutter/material.dart';

/// Preferências do aplicativo, gravadas na tabela `settings` do SQLite para
/// que o tratador de notificações em segundo plano também consiga lê-las.
class AppSettings {
  final ThemeMode themeMode;
  final double textScale;
  final bool reduceMotion;
  final bool privacyMode; // notificações sem nome do medicamento
  final bool vibration;
  final int snoozeMinutes; // "Lembrar em X min"
  final int postponeMinutes; // "Adiar"
  final int repeatEveryMinutes; // repetição quando não há resposta
  final int maxRepeats;
  final int advanceMinutes; // aviso antecipado (0 = desligado)
  final int lateAfterMinutes;
  final int missedAfterMinutes;
  final bool dailySummary;
  final String dailySummaryTime; // HH:mm
  final bool onboardingDone;
  final int? activeProfileId;
  final bool demoData;

  /// Toca o lembrete pelo canal de ALARME (soa mesmo no modo silencioso).
  final bool alarmSound;

  /// Notificação fixa: só sai com TOMEI / ADIAR (não some ao deslizar).
  final bool persistent;

  /// Abre a tela de alarme por cima da tela bloqueada.
  final bool fullScreen;

  /// Repete o som até a pessoa responder.
  final bool insistent;

  /// Paisagem animada no topo da tela Hoje.
  final bool landscape;

  /// Frase animada ao confirmar uma dose.
  final bool phrases;

  /// Som exclusivo do Meu Remédio nos lembretes (senão, o som do aparelho).
  final bool customSound;

  /// Cartão "Reflexão do dia" na tela Hoje.
  final bool dailyReflection;

  /// Proteção dos lembretes: serviço discreto que mantém o app ativo para
  /// os alarmes tocarem com a tela desligada (Asus, Xiaomi etc.).
  final bool guardian;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.textScale = 1.0,
    this.reduceMotion = false,
    this.privacyMode = false,
    this.vibration = true,
    this.snoozeMinutes = 10,
    this.postponeMinutes = 30,
    this.repeatEveryMinutes = 10,
    this.maxRepeats = 2,
    this.advanceMinutes = 0,
    this.lateAfterMinutes = 15,
    this.missedAfterMinutes = 240,
    this.dailySummary = false,
    this.dailySummaryTime = '07:00',
    this.onboardingDone = false,
    this.activeProfileId,
    this.demoData = false,
    this.alarmSound = true,
    this.persistent = true,
    this.fullScreen = true,
    this.insistent = false,
    this.landscape = true,
    this.phrases = true,
    this.customSound = false,
    this.dailyReflection = true,
    this.guardian = true,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    double? textScale,
    bool? reduceMotion,
    bool? privacyMode,
    bool? vibration,
    int? snoozeMinutes,
    int? postponeMinutes,
    int? repeatEveryMinutes,
    int? maxRepeats,
    int? advanceMinutes,
    int? lateAfterMinutes,
    int? missedAfterMinutes,
    bool? dailySummary,
    String? dailySummaryTime,
    bool? onboardingDone,
    int? activeProfileId,
    bool? demoData,
    bool? alarmSound,
    bool? persistent,
    bool? fullScreen,
    bool? insistent,
    bool? landscape,
    bool? phrases,
    bool? customSound,
    bool? dailyReflection,
    bool? guardian,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        textScale: textScale ?? this.textScale,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        privacyMode: privacyMode ?? this.privacyMode,
        vibration: vibration ?? this.vibration,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        postponeMinutes: postponeMinutes ?? this.postponeMinutes,
        repeatEveryMinutes: repeatEveryMinutes ?? this.repeatEveryMinutes,
        maxRepeats: maxRepeats ?? this.maxRepeats,
        advanceMinutes: advanceMinutes ?? this.advanceMinutes,
        lateAfterMinutes: lateAfterMinutes ?? this.lateAfterMinutes,
        missedAfterMinutes: missedAfterMinutes ?? this.missedAfterMinutes,
        dailySummary: dailySummary ?? this.dailySummary,
        dailySummaryTime: dailySummaryTime ?? this.dailySummaryTime,
        onboardingDone: onboardingDone ?? this.onboardingDone,
        activeProfileId: activeProfileId ?? this.activeProfileId,
        demoData: demoData ?? this.demoData,
        alarmSound: alarmSound ?? this.alarmSound,
        persistent: persistent ?? this.persistent,
        fullScreen: fullScreen ?? this.fullScreen,
        insistent: insistent ?? this.insistent,
        landscape: landscape ?? this.landscape,
        phrases: phrases ?? this.phrases,
        customSound: customSound ?? this.customSound,
        dailyReflection: dailyReflection ?? this.dailyReflection,
        guardian: guardian ?? this.guardian,
      );

  Map<String, String> toKv() => {
        'themeMode': themeMode.name,
        'textScale': '$textScale',
        'reduceMotion': '$reduceMotion',
        'privacyMode': '$privacyMode',
        'vibration': '$vibration',
        'snoozeMinutes': '$snoozeMinutes',
        'postponeMinutes': '$postponeMinutes',
        'repeatEveryMinutes': '$repeatEveryMinutes',
        'maxRepeats': '$maxRepeats',
        'advanceMinutes': '$advanceMinutes',
        'lateAfterMinutes': '$lateAfterMinutes',
        'missedAfterMinutes': '$missedAfterMinutes',
        'dailySummary': '$dailySummary',
        'dailySummaryTime': dailySummaryTime,
        'onboardingDone': '$onboardingDone',
        'activeProfileId': activeProfileId?.toString() ?? '',
        'demoData': '$demoData',
        'alarmSound': '$alarmSound',
        'persistent': '$persistent',
        'fullScreen': '$fullScreen',
        'insistent': '$insistent',
        'landscape': '$landscape',
        'phrases': '$phrases',
        // Chave nova: a versão 122 ligava o som próprio para todos; agora ele
        // começa desligado e só vale se a pessoa escolher.
        'mrSound': '$customSound',
        'dailyReflection': '$dailyReflection',
        'guardian': '$guardian',
      };

  /// Só o que muda os lembretes agendados (tema, fonte e frases não contam).
  String get notificationSignature => [
        privacyMode, vibration, snoozeMinutes, postponeMinutes, repeatEveryMinutes, maxRepeats,
        advanceMinutes, alarmSound, persistent, fullScreen, insistent, customSound,
      ].join('|');

  factory AppSettings.fromKv(Map<String, String> kv) {
    const d = AppSettings();
    bool b(String k, bool def) => kv[k] == null ? def : kv[k] == 'true';
    int i(String k, int def) => int.tryParse(kv[k] ?? '') ?? def;
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere((t) => t.name == kv['themeMode'], orElse: () => d.themeMode),
      textScale: double.tryParse(kv['textScale'] ?? '') ?? d.textScale,
      reduceMotion: b('reduceMotion', d.reduceMotion),
      privacyMode: b('privacyMode', d.privacyMode),
      vibration: b('vibration', d.vibration),
      snoozeMinutes: i('snoozeMinutes', d.snoozeMinutes),
      postponeMinutes: i('postponeMinutes', d.postponeMinutes),
      repeatEveryMinutes: i('repeatEveryMinutes', d.repeatEveryMinutes),
      maxRepeats: i('maxRepeats', d.maxRepeats),
      advanceMinutes: i('advanceMinutes', d.advanceMinutes),
      lateAfterMinutes: i('lateAfterMinutes', d.lateAfterMinutes),
      missedAfterMinutes: i('missedAfterMinutes', d.missedAfterMinutes),
      dailySummary: b('dailySummary', d.dailySummary),
      dailySummaryTime: kv['dailySummaryTime'] ?? d.dailySummaryTime,
      onboardingDone: b('onboardingDone', d.onboardingDone),
      activeProfileId: int.tryParse(kv['activeProfileId'] ?? ''),
      demoData: b('demoData', d.demoData),
      alarmSound: b('alarmSound', d.alarmSound),
      persistent: b('persistent', d.persistent),
      fullScreen: b('fullScreen', d.fullScreen),
      insistent: b('insistent', d.insistent),
      landscape: b('landscape', d.landscape),
      phrases: b('phrases', d.phrases),
      // O som próprio usa categorias novas de notificação, que no Asus não
      // aparecem com a tela bloqueada. Fica sempre desligado: os lembretes
      // usam as categorias de sempre, como na versão que funcionava.
      customSound: false,
      dailyReflection: b('dailyReflection', d.dailyReflection),
      guardian: b('guardian', d.guardian),
    );
  }
}

// Gera imagens (prints) das principais telas com dados de demonstração.
// Executado no GitHub Actions com:
//   flutter test --update-goldens --dart-define=PRINTS=true --dart-define=FLUTTER_ROOT=$FLUTTER_ROOT test/prints_test.dart
// Sem PRINTS=true os testes são ignorados.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:meu_remedio/app.dart';
import 'package:meu_remedio/core/theme.dart';
import 'package:meu_remedio/data/database.dart';
import 'package:meu_remedio/data/models.dart';
import 'package:meu_remedio/data/settings.dart';
import 'package:meu_remedio/services/backup_service.dart';
import 'package:meu_remedio/services/dose_service.dart';
import 'package:meu_remedio/services/notification_service.dart';
import 'package:meu_remedio/services/reliability.dart';
import 'package:meu_remedio/state/app_state.dart';
import 'package:meu_remedio/ui/screens/medication_detail_screen.dart';
import 'package:meu_remedio/ui/screens/medication_form_screen.dart';
import 'package:meu_remedio/ui/screens/alarm_screen.dart';
import 'package:meu_remedio/ui/screens/profile_hub_screen.dart';
import 'package:meu_remedio/ui/screens/reliability_screen.dart';
import 'package:meu_remedio/ui/screens/onboarding_screen.dart';
import 'package:meu_remedio/ui/screens/prn_screen.dart';
import 'package:meu_remedio/ui/screens/reports_screen.dart';
import 'package:meu_remedio/ui/screens/settings_screen.dart';
import 'package:meu_remedio/ui/screens/stock_detail_screen.dart';
import 'package:meu_remedio/ui/widgets/landscape.dart';
import 'package:meu_remedio/ui/widgets/celebration.dart';
import 'package:meu_remedio/data/phrases.dart';
import 'package:meu_remedio/data/reflections.dart';
import 'package:meu_remedio/ui/screens/reflection_screen.dart';
import 'package:meu_remedio/ui/screens/water_screen.dart';
import 'package:meu_remedio/services/water_service.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _enabled = bool.fromEnvironment('PRINTS');
const _flutterRoot = String.fromEnvironment('FLUTTER_ROOT');

Future<void> _loadFonts() async {
  // Fonte do app (embutida em assets/fonts).
  final jakarta = FontLoader(appFont);
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    jakarta.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await jakarta.load();
  // Fonte serifada dos textos de leitura (assets/fonts_serif).
  final lora = FontLoader('Lora');
  for (final f in Directory('assets/fonts_serif').listSync().whereType<File>()) {
    if (f.path.endsWith('.ttf')) lora.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await lora.load();
  // Roboto como reserva e os ícones do Material, do próprio SDK.
  final dir = Directory('$_flutterRoot/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final roboto = FontLoader('Roboto');
  final icons = FontLoader('MaterialIcons');
  for (final f in dir.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    final data = f.readAsBytes().then((b) => ByteData.view(b.buffer));
    if (name.startsWith('Roboto-') && name.endsWith('.ttf') && !name.contains('Italic')) roboto.addFont(data);
    if (name.startsWith('MaterialIcons')) icons.addFont(data);
  }
  await roboto.load();
  await icons.load();
}

ReliabilityReport _report({bool ok = true}) => ReliabilityReport(
      notifications: true,
      exactAlarms: true,
      batteryUnrestricted: ok,
      fullScreenAllowed: ok,
      fullScreenWanted: true,
      powerSave: false,
      manufacturer: 'motorola',
      scheduled: 46,
      nextReminder: DateTime.now().add(const Duration(minutes: 95)),
      lastError: null,
    );

var _dbCounter = 0;

Future<AppState> _makeState(WidgetTester tester) async {
  late AppState app;
  await tester.runAsync(() async {
    final path = '${Directory.systemTemp.path}/prints_${pid}_${_dbCounter++}.db';
    if (File(path).existsSync()) File(path).deleteSync();
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, v) => AppDatabase.createSchema(d),
      ),
    );
    final adb = AppDatabase.forTesting(db);
    final profileId = await DemoData.create(adb);
    await adb.updateProfile(const Profile(name: 'Júlio César', relation: 'Eu', color: 0xFF0E7C66).copyWith(id: profileId));
    await adb.insertProfile(const Profile(name: 'Mãe', relation: 'Mãe', color: 0xFFD9488B));
    await adb.saveSettings(AppSettings(onboardingDone: true, activeProfileId: profileId));
    // Primeira dose de hoje registrada, para mostrar situações diferentes.
    final meds = await adb.medications(profileId);
    final now = DateTime.now();
    final los = meds.firstWhere((m) => m.name == 'Losartana');
    final t = DateTime(now.year, now.month, now.day, 8);
    if (now.isAfter(t)) await DoseService.confirmTaken(adb, los.id!, t, takenAt: t.add(const Duration(minutes: 4)));
    app = AppState(testMode: true);
    await app.init();
  });
  return app;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Widget _wrap(AppState app, Widget home, {ThemeMode mode = ThemeMode.light, double textScale = 1}) =>
    ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    );

Future<void> _shot(WidgetTester tester, String name, {double height = 844}) async {
  tester.view.physicalSize = Size(390 * 2.0, height * 2.0);
  tester.view.devicePixelRatio = 2.0;
  await _settle(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('prints/$name.png'));
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('pt_BR');
    if (_enabled) await _loadFonts();
    LandscapeDebug.frozenSeconds = 12;
  });

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byKey(const Key('mainNav')), matching: find.text(label)));
    await _settle(tester);
  }

  testWidgets('01 hoje', (tester) async {
    final app = await _makeState(tester);
    app.reliability = _report();
    await tester.pumpWidget(_wrap(app, const MainShell()));
    await _shot(tester, '01-hoje', height: 1700);
  }, skip: !_enabled);

  testWidgets('01e hoje sem paisagem', (tester) async {
    final app = await _makeState(tester);
    app.settings = app.settings.copyWith(landscape: false);
    await tester.pumpWidget(_wrap(app, const MainShell()));
    await _shot(tester, '01e-hoje-sem-paisagem');
  }, skip: !_enabled);

  for (final (name, h, m, dark) in const [
    ('01a-amanhecer', 5, 40, false),
    ('01b-manha', 9, 30, false),
    ('01c-por-do-sol', 18, 50, false),
    ('01d-noite', 22, 30, true),
  ]) {
    testWidgets('paisagem $name', (tester) async {
      final app = await _makeState(tester);
      final n = DateTime.now();
      LandscapeDebug.fixedTime = DateTime(n.year, n.month, n.day, h, m);
      await tester.pumpWidget(_wrap(app, const MainShell(), mode: dark ? ThemeMode.dark : ThemeMode.light));
      await _shot(tester, name, height: 900);
      LandscapeDebug.fixedTime = null;
    }, skip: !_enabled);
  }

  for (var i = 0; i < 6; i++) {
    testWidgets('frase $i', (tester) async {
      final app = await _makeState(tester);
      final ph = allPhrases[(i * 89 + 7) % allPhrases.length];
      await tester.pumpWidget(_wrap(
        app,
        CelebrationScreen(
          phrase: ph,
          headline: 'Dose registrada',
          detail: 'Losartana 50 mg • 08:04',
          onUndo: () {},
          reflection: i.isEven ? DailyReflection.forDay(DateTime(2026, 12, 17 + i)) : null,
          date: DateTime(2026, 12, 17 + i),
          background: i,
          textStyle: i % celebrationTextStyles,
          palette: (i * 3) % 8,
        ),
      ));
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      await tester.pump(const Duration(milliseconds: 2800));
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('prints/frase-$i.png'));
    }, skip: !_enabled);
  }

  for (final (name, dark) in const [('21-reflexao', false), ('21b-reflexao-escuro', true)]) {
    testWidgets('reflexão $name', (tester) async {
      final app = await _makeState(tester);
      final d = DateTime(2026, 12, 17);
      await tester.pumpWidget(_wrap(
        app,
        ReflectionScreen(reflection: DailyReflection.forDay(d), date: d),
        mode: dark ? ThemeMode.dark : ThemeMode.light,
      ));
      await _shot(tester, name, height: 1500);
    }, skip: !_enabled);
  }

  testWidgets('02 hoje escuro', (tester) async {
    final app = await _makeState(tester);
    app.reliability = _report(ok: false);
    await tester.pumpWidget(_wrap(app, const MainShell(), mode: ThemeMode.dark));
    await _shot(tester, '02-hoje-escuro-alerta', height: 1700);
  }, skip: !_enabled);

  testWidgets('03 hoje fonte grande', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const MainShell(), textScale: 1.3));
    await _shot(tester, '03-hoje-fonte-130', height: 1900);
  }, skip: !_enabled);

  testWidgets('04 alarme', (tester) async {
    final app = await _makeState(tester);
    final los = app.meds.firstWhere((m) => m.name == 'Losartana');
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day, 20);
    await tester.pumpWidget(_wrap(app, DoseAlarmScreen(payload: DosePayload(los.id!, t))));
    await _shot(tester, '04-alarme');
  }, skip: !_enabled);

  testWidgets('05 remédios', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const MainShell()));
    await _settle(tester);
    await tab(tester, 'Remédios');
    await _shot(tester, '05-remedios');
  }, skip: !_enabled);

  testWidgets('06 detalhes', (tester) async {
    final app = await _makeState(tester);
    final m = app.meds.firstWhere((m) => m.name == 'Losartana');
    await tester.pumpWidget(_wrap(app, MedicationDetailScreen(medId: m.id!)));
    await _shot(tester, '06-detalhes', height: 1800);
  }, skip: !_enabled);

  testWidgets('07 cadastro', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const MedicationFormScreen()));
    await _shot(tester, '07-cadastro-1', height: 1400);
    await tester.enterText(find.byType(TextField).first, 'Metformina');
    await tester.tap(find.text('Continuar'));
    await _shot(tester, '08-cadastro-2-horarios', height: 1500);
    await tester.tap(find.text('Continuar'));
    await _shot(tester, '09-cadastro-3-estoque');
    await tester.tap(find.text('Continuar'));
    await _shot(tester, '10-cadastro-4-detalhes', height: 1300);
  }, skip: !_enabled);

  testWidgets('11 histórico', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const MainShell()));
    await _settle(tester);
    await tab(tester, 'Histórico');
    await _shot(tester, '11-historico-calendario', height: 1500);
    await tester.tap(find.text('Registros'));
    await _shot(tester, '12-historico-registros');
  }, skip: !_enabled);

  testWidgets('13 relatórios', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const ReportsScreen()));
    await _shot(tester, '13-relatorios', height: 1900);
  }, skip: !_enabled);

  testWidgets('14 mais', (tester) async {
    final app = await _makeState(tester);
    app.reliability = _report();
    await tester.pumpWidget(_wrap(app, const ProfileHubScreen()));
    await _shot(tester, '14-mais', height: 1300);
  }, skip: !_enabled);

  testWidgets('15 garantia', (tester) async {
    final app = await _makeState(tester);
    app.reliability = _report(ok: false);
    await tester.pumpWidget(_wrap(app, const ReliabilityScreen()));
    await _shot(tester, '15-garantia-lembretes', height: 2100);
  }, skip: !_enabled);

  testWidgets('16 estoque', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const StockScreen()));
    await _shot(tester, '16-estoque');
    final m = app.meds.firstWhere((m) => m.name == 'Losartana');
    await tester.pumpWidget(_wrap(app, StockDetailScreen(medId: m.id!)));
    await _shot(tester, '17-estoque-detalhe');
  }, skip: !_enabled);

  testWidgets('18 uso eventual', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const PrnScreen()));
    await _shot(tester, '18-uso-eventual');
  }, skip: !_enabled);

  testWidgets('19 ajustes', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const SettingsScreen()));
    await _shot(tester, '19-ajustes', height: 1700);
  }, skip: !_enabled);

  void sampleWater() {
    final n = DateTime.now();
    final days = <String, List<WaterSip>>{};
    const totals = [2250, 1800, 2000, 2400, 2100, 2000];
    for (var i = 0; i < totals.length; i++) {
      final d = DateTime(n.year, n.month, n.day - (totals.length - i));
      days[waterDayKey(d)] = [WaterSip(DateTime(d.year, d.month, d.day, 10), totals[i])];
    }
    final t = DateTime(n.year, n.month, n.day);
    days[waterDayKey(t)] = [
      WaterSip(t.add(const Duration(hours: 8, minutes: 10)), 250),
      WaterSip(t.add(const Duration(hours: 10, minutes: 5)), 500),
      WaterSip(t.add(const Duration(hours: 12, minutes: 40)), 250),
      WaterSip(t.add(const Duration(hours: 14, minutes: 15)), 250),
    ];
    WaterStore.instance.useMemory(settings: const WaterSettings(reminders: true), days: days);
  }

  testWidgets('21 água', (tester) async {
    final app = await _makeState(tester);
    sampleWater();
    await tester.pumpWidget(_wrap(app, const WaterScreen()));
    await _shot(tester, '21-agua', height: 2300);
  }, skip: !_enabled);

  testWidgets('22 água escuro', (tester) async {
    final app = await _makeState(tester);
    sampleWater();
    await tester.pumpWidget(_wrap(app, const WaterScreen(), mode: ThemeMode.dark));
    await _shot(tester, '22-agua-escuro', height: 1200);
  }, skip: !_enabled);

  testWidgets('23 hoje com água', (tester) async {
    final app = await _makeState(tester);
    sampleWater();
    app.reliability = _report();
    await tester.pumpWidget(_wrap(app, const MainShell()));
    await _shot(tester, '23-hoje-com-agua', height: 1700);
  }, skip: !_enabled);

  testWidgets('20 apresentação', (tester) async {
    final app = await _makeState(tester);
    await tester.pumpWidget(_wrap(app, const OnboardingFlow()));
    await _shot(tester, '20-apresentacao');
  }, skip: !_enabled);
}

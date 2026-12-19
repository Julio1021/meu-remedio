import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'services/notification_service.dart';
import 'services/water_service.dart';
import 'state/app_state.dart';
import 'ui/screens/alarm_screen.dart';
import 'ui/screens/history_screen.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/medications_screen.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/profile_hub_screen.dart';
import 'ui/screens/water_screen.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class MeuRemedioApp extends StatelessWidget {
  const MeuRemedioApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Meu Remédio',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: s.themeMode,
      themeAnimationDuration: s.reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
      color: AppColors.primary,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        // Respeita a fonte do sistema e aplica o ajuste do app por cima.
        final system = mq.textScaler.scale(1);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear((system * s.textScale).clamp(0.8, 2.0)),
            disableAnimations: s.reduceMotion || mq.disableAnimations,
          ),
          child: child!,
        );
      },
      home: const RootGate(),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.ready) return const SplashScreen();
    if (app.initError != null) return _StartupError(app.initError!);
    if (!app.settings.onboardingDone || app.activeProfile == null) return const OnboardingFlow();
    return const MainShell();
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                child: const Icon(Icons.medication_rounded, size: 54, color: AppColors.primary),
              ),
              const SizedBox(height: 22),
              const Text('Meu Remédio',
                  style: TextStyle(fontFamily: appFont, color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
              const SizedBox(height: 6),
              Text('Cada dose, no horário certo.',
                  style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.85), fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

/// Estrutura principal: 4 abas (Hoje, Remédios, Histórico, Mais).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  late final AppState _app;
  bool _alarmOpen = false;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _app.onDoseTap = _openAlarm;
    WaterStore.instance.onOpenRequest = _openWater;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = _app.takePendingTap();
      if (p != null) _openAlarm(p);
      if (WaterStore.instance.takeOpenRequest()) _openWater();
    });
  }

  @override
  void dispose() {
    _app.onDoseTap = null;
    if (WaterStore.instance.onOpenRequest == _openWater) WaterStore.instance.onOpenRequest = null;
    super.dispose();
  }

  /// Toque na notificação de água: abre a tela da água (nunca por cima do alarme de dose).
  void _openWater() {
    if (_alarmOpen || _waterOpen) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    _waterOpen = true;
    nav.push(MaterialPageRoute(builder: (_) => const WaterScreen())).whenComplete(() => _waterOpen = false);
  }

  bool _waterOpen = false;

  /// Toque (ou tela cheia) de uma notificação de dose: abre a tela de alarme.
  Future<void> _openAlarm(DosePayload p) async {
    if (_alarmOpen) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    _alarmOpen = true;
    if (mounted) setState(() => _index = 0);
    await nav.push(PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => DoseAlarmScreen(payload: p),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
    _alarmOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    const pages = [HomeScreen(), MedicationsScreen(), HistoryScreen(), ProfileHubScreen()];
    final problems = context.select<AppState, int>((a) => a.reliability?.problems ?? 0);
    return Scaffold(
      body: IndexedStack(index: _index, children: [
        // Só a aba visível anima (poupa bateria).
        for (var i = 0; i < pages.length; i++) TickerMode(enabled: i == _index, child: pages[i]),
      ]),
      bottomNavigationBar: KeyedSubtree(
        key: const Key('mainNav'),
        child: context.isDark
            ? _darkNav(problems)
            : _GlassNavBar(
                index: _index,
                // Na aba Hoje, o fundo atrás da barra continua o degradê limão.
                backdrop: _index == 0 ? AppColors.homeBottom : AppColors.glassBg,
                problems: problems,
                onSelect: (i) => setState(() => _index = i),
              ),
      ),
    );
  }

  /// Barra do tema escuro (como sempre foi).
  Widget _darkNav(int problems) => DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: context.tones.line))),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today_rounded), label: 'Hoje'),
            const NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication_rounded), label: 'Remédios'),
            const NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Histórico'),
            NavigationDestination(
              icon: Badge(isLabelVisible: problems > 0, backgroundColor: AppColors.coral, child: const Icon(Icons.grid_view_outlined)),
              selectedIcon: Badge(isLabelVisible: problems > 0, backgroundColor: AppColors.coral, child: const Icon(Icons.grid_view_rounded)),
              label: 'Mais',
            ),
          ],
        ),
      );
}

/// Barra inferior do tema claro: vidro flutuante com o item ativo numa
/// pílula branca com sombra (ícone e texto pretos).
class _GlassNavBar extends StatelessWidget {
  final int index;
  final int problems;
  final ValueChanged<int> onSelect;
  final Color backdrop;
  const _GlassNavBar({required this.index, required this.problems, required this.onSelect, required this.backdrop});

  static const _items = [
    (Icons.today_outlined, Icons.today_rounded, 'Hoje'),
    (Icons.medication_outlined, Icons.medication_rounded, 'Remédios'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Histórico'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Mais'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: backdrop,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 6, 14, 10 + bottom),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [
              BoxShadow(color: Color(0x1F141A0A), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -8),
              BoxShadow(color: Color(0x0F141A0A), blurRadius: 3, offset: Offset(0, 1)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF8F9F5), Color(0xFFEDEFE9)],
                ),
                border: Border.all(color: Colors.white, width: 1.2),
              ),
              child: Row(children: [
                for (var i = 0; i < _items.length; i++) Expanded(child: _navItem(context, i, reduce)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, int i, bool reduce) {
    final (icon, selectedIcon, label) = _items[i];
    final sel = i == index;
    final t = context.tones;
    Widget ic = Icon(sel ? selectedIcon : icon, size: 24, color: sel ? AppColors.ink : t.ink2);
    if (i == 3 && problems > 0) ic = Badge(backgroundColor: AppColors.coral, child: ic);
    return Semantics(
      button: true,
      selected: sel,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!sel) HapticFeedback.selectionClick();
          onSelect(i);
        },
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          height: 62,
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.white.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(30),
            boxShadow: sel ? const [BoxShadow(color: Color(0x1A141A0A), blurRadius: 14, offset: Offset(0, 4), spreadRadius: -2)] : const [],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            ic,
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: appFont,
                    fontSize: 12.5,
                    height: 1.1,
                    fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                    color: sel ? AppColors.ink : t.ink2,
                  )),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Mostrada só se o app não conseguir abrir os próprios dados.
class _StartupError extends StatelessWidget {
  final String error;
  const _StartupError(this.error);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.danger),
              const SizedBox(height: 16),
              Text('Não consegui abrir os seus dados', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text('Feche o app e abra de novo. Se continuar, reinicie o celular. '
                  'Seus lembretes já programados continuam valendo.'),
              const SizedBox(height: 16),
              Text(error, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );
}

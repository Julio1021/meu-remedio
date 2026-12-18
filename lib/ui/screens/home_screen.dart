import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/reflections.dart';
import '../../domain/schedule_engine.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/landscape.dart';
import 'medication_form_screen.dart';
import 'prn_screen.dart';
import 'reflection_screen.dart';
import 'profiles_screen.dart';
import 'reliability_screen.dart';
import 'stock_detail_screen.dart';

/// Aba "Hoje": o que tomar agora, o dia em linha do tempo e a semana.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Dia escolhido na faixa da semana; nulo = hoje (acompanha a virada do dia).
  DateTime? _picked;

  // A semana só é lida de novo quando os dados mudam (não a cada minuto).
  Future<List<DoseView>>? _weekFuture;
  Object? _weekKey;

  DateTime get _day => _picked ?? dayOnly(DateTime.now());

  Future<List<DoseView>> _week(AppState app, DateTime from, DateTime to) {
    final key = (from, identityHashCode(app.today), app.meds.length);
    if (_weekFuture == null || key != _weekKey) {
      _weekKey = key;
      _weekFuture = app.dosesBetween(from, to);
    }
    return _weekFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = dayOnly(DateTime.now());
    final weekFrom = DateTime(today.year, today.month, today.day - 3);
    final weekTo = DateTime(today.year, today.month, today.day + 4);
    // Um dia escolhido que saiu da faixa (passou a meia-noite) volta para hoje.
    if (_picked != null && (_picked!.isBefore(weekFrom) || !_picked!.isBefore(weekTo))) _picked = null;
    final isToday = _day == today;
    final problems = app.reliability?.problems ?? 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.isDark ? null : AppColors.homeTop,
        body: _HomeBackdrop(child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: RefreshIndicator(
            onRefresh: () => app.refresh(),
            child: FutureBuilder<List<DoseView>>(
              future: _week(app, weekFrom, weekTo),
              builder: (context, weekSnap) {
                final week = weekSnap.data ?? const <DoseView>[];
                final dayDoses = isToday ? app.today : week.where((d) => dayOnly(d.scheduledAt) == _day).toList();
                return ListView(
                  padding: const EdgeInsets.only(bottom: 32),
                  children: [
                    _Header(problems: problems),
                    _GardenCaption(),
                    _WeekStrip(
                      from: weekFrom,
                      selected: _day,
                      doses: week,
                      today: today,
                      todayDoses: app.today,
                      onSelect: (d) {
                        HapticFeedback.selectionClick();
                        setState(() => _picked = d == today ? null : d);
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (app.meds.isEmpty)
                          _Welcome()
                        else if (isToday) ...[
                          if (app.nextDose != null) ...[
                            const SizedBox(height: 16),
                            _NowCard(group: _group(app.today, app.nextDose!)),
                          ] else if (app.today.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const _AllDoneCard(),
                          ],
                          _Shortcuts(),
                          if (app.settings.dailyReflection) ...[
                            const SizedBox(height: 12),
                            const _ReflectionTeaser(),
                          ],
                        ],
                        if (app.meds.isNotEmpty) ..._timeline(context, dayDoses, isToday),
                      ]),
                    ),
                  ],
                );
              },
            ),
          ),
        )),
      ),
    );
  }

  /// Doses em aberto no mesmo horário da próxima dose (tomadas juntas).
  List<DoseView> _group(List<DoseView> today, DoseView next) => today
      .where((d) => d.isOpen && d.status != DoseStatus.missed && d.scheduledAt == next.scheduledAt)
      .toList();

  List<Widget> _timeline(BuildContext context, List<DoseView> doses, bool isToday) {
    final title = isToday ? 'Agenda de hoje' : fmtLongDate(_day);
    if (doses.isEmpty) {
      return [
        SectionTitle(title),
        Panel(
          child: Row(children: [
            Icon(Icons.event_available_rounded, color: context.cs.primary),
            const SizedBox(width: 12),
            Expanded(child: Text('Nenhuma dose programada neste dia.', style: context.tt.bodyMedium)),
          ]),
        ),
      ];
    }
    final taken = doses.where((d) => d.status == DoseStatus.taken).length;
    const periods = [
      ('Madrugada', 0, 5, Icons.bedtime_rounded),
      ('Manhã', 5, 12, Icons.wb_twilight_rounded),
      ('Tarde', 12, 18, Icons.wb_sunny_rounded),
      ('Noite', 18, 24, Icons.nights_stay_rounded),
    ];
    final count = '$taken de ${doses.length} tomadas';
    final out = <Widget>[
      SectionTitle(title,
          trailing: context.isDark
              ? Text(count)
              // Tema claro: contador em limão fluorescente.
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.limeNeon, borderRadius: BorderRadius.circular(20)),
                  child: Text(count, style: const TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                )),
    ];
    for (final (name, from, to, icon) in periods) {
      final list = doses.where((d) => d.scheduledAt.hour >= from && d.scheduledAt.hour < to).toList();
      if (list.isEmpty) continue;
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
        child: Row(children: [
          Icon(icon, size: 18, color: context.tones.ink3),
          const SizedBox(width: 6),
          Text(name, style: context.tt.titleSmall?.copyWith(color: context.tones.ink2)),
        ]),
      ));
      for (final d in list) {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: DoseTile(d)));
      }
    }
    return out;
  }
}

/// Topo da tela Hoje: paisagem viva com o horário real, saudação e o
/// "jardim do dia" (uma flor por dose de hoje).
class _Header extends StatelessWidget {
  final int problems;
  const _Header({required this.problems});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = app.activeProfile!;
    final now = LandscapeDebug.fixedTime ?? DateTime.now();
    final s = app.settings;
    final top = MediaQuery.paddingOf(context).top;
    final sky = SkyPalette.at(now);
    final onSky = s.landscape && sky.darkSky;
    final ink = onSky ? Colors.white : context.cs.onSurface;
    final ink2 = onSky ? Colors.white.withValues(alpha: 0.82) : context.tones.ink2;
    final flowers = [
      for (final d in app.today)
        if (d.status != DoseStatus.cancelled)
          FlowerSpec(
            d.key,
            d.med.color,
            switch (d.status) {
              DoseStatus.taken => FlowerState.bloom,
              DoseStatus.missed || DoseStatus.skipped => FlowerState.missed,
              _ => FlowerState.bud,
            },
          ),
    ];
    final allDone = app.today.isNotEmpty && app.today.every((d) => d.status == DoseStatus.taken || d.status == DoseStatus.cancelled);

    final content = Padding(
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _GlassChip(
            onSky: onSky,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilesScreen())),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Color(p.color),
                child: Text(p.name.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(p.name.split(' ').first,
                    overflow: TextOverflow.ellipsis, style: context.tt.titleSmall?.copyWith(color: ink)),
              ),
              if (app.profiles.length > 1) Icon(Icons.expand_more_rounded, size: 20, color: ink2),
            ]),
          ),
          const Spacer(),
          _GlassRound(
            onSky: onSky,
            icon: problems > 0 ? Icons.gpp_maybe_outlined : Icons.verified_user_outlined,
            tooltip: 'Garantia dos lembretes',
            dot: problems > 0,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReliabilityScreen())),
          ),
          const SizedBox(width: 8),
          _GlassRound(
            onSky: onSky,
            icon: Icons.add_rounded,
            tooltip: 'Adicionar remédio',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicationFormScreen())),
          ),
        ]),
        const SizedBox(height: 18),
        // Texto limitado à esquerda: o sol e a lua passam pela direita.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * (s.landscape ? 0.6 : 1)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fmtLongDate(now).toUpperCase(), style: context.tt.labelSmall?.copyWith(color: ink2)),
            const SizedBox(height: 4),
            Text('${greeting(now)}, ${p.name.split(' ').first}',
                style: context.tt.headlineLarge?.copyWith(
                  color: ink,
                  shadows: onSky ? const [Shadow(color: Color(0x55000000), blurRadius: 12)] : null,
                )),
          ]),
        ),
      ]),
    );

    if (!s.landscape) return content;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: onSky ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: LivingLandscape(
        height: top + 292,
        groundColor: context.isDark ? Theme.of(context).scaffoldBackgroundColor : AppColors.homeTop,
        flowers: flowers,
        celebrate: allDone,
        animate: !(s.reduceMotion || MediaQuery.disableAnimationsOf(context)),
        child: content,
      ),
    );
  }
}

/// Fundo translúcido para botões sobre o céu.
class _GlassChip extends StatelessWidget {
  final bool onSky;
  final VoidCallback onTap;
  final Widget child;
  const _GlassChip({required this.onSky, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: ShapeDecoration(shape: const StadiumBorder(), shadows: onSky || context.isDark ? null : _softShadow),
        child: Material(
          color: onSky ? Colors.white.withValues(alpha: 0.16) : (context.isDark ? context.cs.surface.withValues(alpha: 0.88) : Colors.white),
          shape: StadiumBorder(
              side: BorderSide(color: onSky ? Colors.white.withValues(alpha: 0.25) : (context.isDark ? context.tones.line : Colors.white))),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.fromLTRB(5, 5, 12, 5), child: child),
          ),
        ),
      );
}

class _GlassRound extends StatelessWidget {
  final bool onSky;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool dot;
  const _GlassRound({required this.onSky, required this.icon, required this.tooltip, required this.onTap, this.dot = false});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: DecoratedBox(
            decoration: ShapeDecoration(shape: const CircleBorder(), shadows: onSky || context.isDark ? null : _softShadow),
            child: Material(
            color: onSky ? Colors.white.withValues(alpha: 0.16) : (context.isDark ? context.cs.surface.withValues(alpha: 0.88) : Colors.white),
            shape: CircleBorder(
                side: BorderSide(color: onSky ? Colors.white.withValues(alpha: 0.25) : (context.isDark ? context.tones.line : Colors.white))),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: context.isDark || onSky ? 46 : 50,
                height: context.isDark || onSky ? 46 : 50,
                child: Stack(alignment: Alignment.center, children: [
                  Icon(icon, size: 22, color: onSky ? Colors.white : context.cs.onSurface),
                  if (dot)
                    Positioned(
                      top: 11,
                      right: 11,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.coral,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          ),
        ),
      );
}

/// Sombra leve dos botões brancos do topo no tema claro.
const _softShadow = [
  BoxShadow(color: Color(0x1F141A0A), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6),
  BoxShadow(color: Color(0x0D141A0A), blurRadius: 2, offset: Offset(0, 1)),
];

/// Legenda do jardim: explica que cada flor é uma dose de hoje.
class _GardenCaption extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final total = app.today.where((d) => d.status != DoseStatus.cancelled).length;
    if (total == 0 || !app.settings.landscape) return const SizedBox.shrink();
    final taken = app.today.where((d) => d.status == DoseStatus.taken).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
      child: Row(children: [
        Icon(Icons.local_florist_rounded, size: 16, color: context.cs.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            taken == total
                ? 'Jardim completo: todas as $total flores de hoje abriram'
                : 'Jardim de hoje: $taken de $total flores abertas — cada dose tomada abre uma',
            style: context.tt.bodySmall,
          ),
        ),
      ]),
    );
  }
}

/// Faixa da semana: três dias antes, hoje e três depois, com anel de progresso.
class _WeekStrip extends StatelessWidget {
  final DateTime from;
  final DateTime selected;
  final DateTime today;
  final List<DoseView> doses;
  final List<DoseView> todayDoses;
  final ValueChanged<DateTime> onSelect;
  const _WeekStrip({
    required this.from,
    required this.selected,
    required this.today,
    required this.doses,
    required this.todayDoses,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (context) {
              final d = DateTime(from.year, from.month, from.day + i);
              final list = d == today ? todayDoses : doses.where((x) => dayOnly(x.scheduledAt) == d).toList();
              final taken = list.where((x) => x.status == DoseStatus.taken).length;
              final missed = list.any((x) => x.status == DoseStatus.missed || x.status == DoseStatus.skipped);
              final sel = d == selected;
              final isToday = d == today;
              final future = d.isAfter(today);
              final ringColor = missed && !isToday ? AppColors.danger : AppColors.success;
              return Semantics(
                button: true,
                selected: sel,
                label: '${fmtLongDate(d)}, ${list.isEmpty ? 'sem doses' : '$taken de ${list.length} tomadas'}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(d),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: !context.isDark
                          ? BoxDecoration(
                              // Tema claro: vidro branco; o dia escolhido fica em
                              // limão fluorescente com contorno preto.
                              color: sel ? AppColors.limeNeon : Colors.white,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                  color: sel ? AppColors.ink : (isToday ? AppColors.ink.withValues(alpha: 0.35) : Colors.white), width: sel ? 2 : 1.5),
                              boxShadow: [
                                BoxShadow(
                                    color: sel ? const Color(0x478CC21A) : const Color(0x0F141A0A),
                                    blurRadius: sel ? 18 : 12,
                                    offset: const Offset(0, 6),
                                    spreadRadius: -3),
                              ],
                            )
                          : BoxDecoration(
                              color: sel ? context.cs.primary : context.cs.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: sel ? context.cs.primary : (isToday ? context.cs.primary.withValues(alpha: 0.5) : t.line), width: 1.5),
                            ),
                      child: Column(children: [
                        Text(isToday ? 'hoje' : fmtWeekdayShort(d),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: sel ? (context.isDark ? context.cs.onPrimary.withValues(alpha: 0.85) : AppColors.ink) : t.ink2,
                            )),
                        const SizedBox(height: 6),
                        ProgressRing(
                          value: list.isEmpty || future ? 0 : taken / list.length,
                          size: 34,
                          stroke: 3.5,
                          color: sel ? (context.isDark ? Colors.white : AppColors.ink) : ringColor,
                          track: sel ? (context.isDark ? Colors.white.withValues(alpha: 0.25) : AppColors.ink.withValues(alpha: 0.14)) : t.surface2,
                          child: Text('${d.day}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: sel ? (context.isDark ? context.cs.onPrimary : AppColors.ink) : context.cs.onSurface,
                              )),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            }),
          ),
      ]),
    );
  }
}

/// Cartão principal: a próxima dose (ou as doses do mesmo horário).
class _NowCard extends StatelessWidget {
  final List<DoseView> group;
  const _NowCard({required this.group});

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    final now = DateTime.now();
    final status = first.status;
    final late = status == DoseStatus.late;
    final snoozed = status == DoseStatus.snoozed && first.record?.snoozedUntil != null;
    final target = snoozed ? parseDtKey(first.record!.snoozedUntil!) : first.scheduledAt;
    final diff = target.difference(now);
    final String label;
    if (late) {
      label = 'ATRASADA • ${fmtDuration(diff)}';
    } else if (snoozed) {
      label = 'ADIADA • TOCA ÀS ${fmtTime(target)}';
    } else if (diff.inMinutes <= 0) {
      label = 'AGORA';
    } else {
      label = 'PRÓXIMA • ${fmtDuration(diff).toUpperCase()}';
    }
    final shown = group.take(3).toList();
    if (!context.isDark) return _glass(context, label: label, late: late, shown: shown);
    return Semantics(
      container: true,
      label: 'Próxima dose às ${fmtTime(first.scheduledAt)}: ${group.map((d) => d.med.displayName).join(', ')}',
      child: Container(
        decoration: BoxDecoration(
          gradient: late
              ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF8A4A00), Color(0xFFD27E05)])
              : AppColors.heroGradient,
          borderRadius: BorderRadius.circular(28),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                  child: Text(label,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 1)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(fmtTime(first.scheduledAt),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  fontFeatures: [FontFeature.tabularFigures()],
                )),
          ]),
          const SizedBox(height: 14),
          for (final d in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                  child: Icon(iconForForm(d.med.form), color: Color(d.med.color), size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.med.displayName,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, height: 1.2)),
                    Text(d.med.doseDescription,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
          if (group.length > shown.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('+ ${group.length - shown.length} no mesmo horário',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w700)),
            ),
          if (group.length == 1 && (first.med.instructions ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, size: 17, color: Colors.white.withValues(alpha: 0.85)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(first.med.instructions!.trim(),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w500, fontSize: 13.5)),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 56,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: late ? const Color(0xFF8A4A00) : AppColors.primaryDark,
                    textStyle: const TextStyle(fontFamily: appFont, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  onPressed: () => _takeAll(context),
                  icon: const Icon(Icons.check_rounded, size: 24),
                  label: Text(group.length > 1 ? 'Tomei as ${group.length}' : 'Tomei'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 56,
              height: 56,
              child: Tooltip(
                message: 'Adiar ou outras opções',
                child: Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _options(context),
                    child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 28),
                  ),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  /// Tema claro: cartão de vidro branco que vira limão no canto (âmbar se
  /// atrasada), com anel do progresso do dia e botão preto com texto limão.
  Widget _glass(BuildContext context, {required String label, required bool late, required List<DoseView> shown}) {
    final first = group.first;
    final t = context.tones;
    final today = context.select<AppState, List<DoseView>>((a) => a.today).where((d) => d.status != DoseStatus.cancelled).toList();
    final taken = today.where((d) => d.status == DoseStatus.taken).length;
    final pct = today.isEmpty ? 0.0 : taken / today.length;
    final accent = late ? AppColors.pending : AppColors.lime;
    return Semantics(
      container: true,
      label: 'Próxima dose às ${fmtTime(first.scheduledAt)}: ${group.map((d) => d.med.displayName).join(', ')}',
      child: Container(
        decoration: glassDecoration(radius: 32, gradient: late ? AppColors.amberHero : AppColors.limeHero),
        padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 2.5)),
            ),
            const SizedBox(width: 8),
            Text(late ? 'ATRASADA' : (label.startsWith('ADIADA') ? 'ADIADA' : 'PRÓXIMA DOSE'),
                style: const TextStyle(fontFamily: appFont, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 2, color: AppColors.ink)),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  // Contagem em limão fluorescente (branco com âmbar se atrasada).
                  decoration: BoxDecoration(
                    color: late ? Colors.white.withValues(alpha: 0.85) : AppColors.limeNeon,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: late ? Colors.white : AppColors.limeNeon),
                    boxShadow: late ? null : const [BoxShadow(color: Color(0x2E8CC21A), blurRadius: 12, offset: Offset(0, 4), spreadRadius: -2)],
                  ),
                  child: Text(_pillText(label),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: appFont,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: late ? const Color(0xFF8A4A00) : AppColors.ink)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(fmtTime(first.scheduledAt),
                      style: const TextStyle(
                        fontFamily: appFont,
                        color: AppColors.ink,
                        fontSize: 58,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -3,
                        fontFeatures: [FontFeature.tabularFigures()],
                      )),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            ProgressRing(
              value: pct,
              size: 92,
              stroke: 8,
              color: AppColors.ink,
              track: Colors.black.withValues(alpha: 0.08),
              child: Container(
                width: 74,
                height: 74,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x14141A0A), blurRadius: 10, offset: Offset(0, 3))],
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${(pct * 100).round()}%',
                        style: const TextStyle(
                            fontFamily: appFont, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: AppColors.ink, height: 1.1)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('de hoje', style: TextStyle(fontFamily: appFont, fontSize: 11.5, fontWeight: FontWeight.w600, color: t.ink2)),
                  ),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          for (final d in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Color(0x10141A0A), blurRadius: 8, offset: Offset(0, 2))],
                  ),
                  child: Icon(iconForForm(d.med.form), color: Color(d.med.color), size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.med.displayName, style: context.tt.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800, height: 1.2)),
                    Text(d.med.doseDescription, style: context.tt.bodyMedium?.copyWith(color: t.ink2, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
          if (group.length > shown.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('+ ${group.length - shown.length} no mesmo horário',
                  style: context.tt.bodyMedium?.copyWith(color: t.ink2, fontWeight: FontWeight.w700)),
            ),
          if (group.length == 1 && (first.med.instructions ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, size: 17, color: t.ink2),
                const SizedBox(width: 6),
                Expanded(child: Text(first.med.instructions!.trim(), style: context.tt.bodyMedium?.copyWith(color: t.ink2, fontSize: 13.5))),
              ]),
            ),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 58,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    foregroundColor: AppColors.lime,
                    textStyle: const TextStyle(fontFamily: appFont, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  onPressed: () => _takeAll(context),
                  icon: const Icon(Icons.check_rounded, size: 24),
                  label: Text(group.length > 1 ? 'Tomei as ${group.length}' : 'Tomei'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Tooltip(
              message: 'Adiar ou outras opções',
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(side: BorderSide(color: Colors.white)),
                elevation: 2,
                shadowColor: const Color(0x33141A0A),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _options(context),
                  child: const SizedBox(width: 58, height: 58, child: Icon(Icons.more_horiz_rounded, color: AppColors.ink, size: 28)),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  /// Texto da pílula do cartão claro (ex.: "em 2 h 15 min", "há 17 min").
  static String _pillText(String label) {
    final i = label.indexOf('•');
    final rest = i < 0 ? label : label.substring(i + 1).trim();
    if (rest == 'AGORA') return 'Agora';
    if (rest.isEmpty) return label;
    return rest[0].toUpperCase() + rest.substring(1).toLowerCase();
  }

  /// "Tomei": registra a dose (ou todas do mesmo horário) e comemora.
  Future<void> _takeAll(BuildContext context) async {
    final first = group.first;
    if (group.length == 1) return quickTake(context, first);
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.mediumImpact();
    for (final d in group) {
      await app.takeDose(d.med.id!, d.scheduledAt);
    }
    await celebrateDose(nav, messenger, app,
        headline: '${group.length} doses registradas',
        detail: group.map((d) => d.med.name).join(' • '),
        onUndo: () async {
          for (final d in group) {
            await app.undoDose(d.med.id!, d.scheduledAt);
          }
        });
  }

  /// Botão "…": adiar ou outras opções.
  Future<void> _options(BuildContext context) =>
      group.length == 1 ? showDoseSheet(context, group.first) : _groupSheet(context, group);

  Future<void> _groupSheet(BuildContext context, List<DoseView> group) => showModalBottomSheet(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Doses das ${fmtTime(group.first.scheduledAt)}', style: c.tt.titleMedium),
            const SizedBox(height: 6),
            for (final m in [10, 30, 60])
              ListTile(
                leading: const Icon(Icons.snooze_rounded, color: AppColors.pending),
                title: Text('Adiar todas ${m == 60 ? '1 hora' : '$m minutos'}'),
                onTap: () async {
                  Navigator.pop(c);
                  final app = context.read<AppState>();
                  DateTime? until;
                  for (final d in group) {
                    until = await app.snoozeDose(d.med.id!, d.scheduledAt, m);
                  }
                  if (context.mounted && until != null) showSnack(context, 'Vou lembrar de novo às ${fmtTime(until)}.');
                },
              ),
            const Divider(),
            for (final d in group)
              ListTile(
                leading: MedAvatar(d.med, size: 36),
                title: Text(d.med.displayName),
                subtitle: const Text('Ver opções desta dose'),
                onTap: () {
                  Navigator.pop(c);
                  showDoseSheet(context, d);
                },
              ),
          ]),
        ),
      );
}

class _AllDoneCard extends StatelessWidget {
  const _AllDoneCard();

  @override
  Widget build(BuildContext context) {
    if (!context.isDark) {
      // Tema claro: vidro que vira limão, selo preto com visto limão.
      return Container(
        decoration: glassDecoration(radius: 30, gradient: AppColors.limeHero),
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: AppColors.lime, size: 32),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tudo certo por hoje', style: context.tt.titleLarge),
              Text('Não há mais doses pendentes.', style: context.tt.bodySmall),
            ]),
          ),
        ]),
      );
    }
    return _dark(context);
  }

  Widget _dark(BuildContext context) => Panel(
        color: AppColors.success.withValues(alpha: context.isDark ? 0.16 : 0.08),
        borderColor: AppColors.success.withValues(alpha: 0.35),
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 32),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tudo certo por hoje', style: context.tt.titleMedium),
              Text('Não há mais doses pendentes.', style: context.tt.bodySmall),
            ]),
          ),
        ]),
      );
}

/// Cartão discreto com a reflexão do dia.
class _ReflectionTeaser extends StatelessWidget {
  const _ReflectionTeaser();

  @override
  Widget build(BuildContext context) {
    final r = DailyReflection.forDay(DateTime.now());
    final t = context.tones;
    return Semantics(
      button: true,
      label: 'Reflexão do dia: ${r.title}. Toque para ler.',
      child: ExcludeSemantics(
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          onTap: () {
            context.read<AppState>().markReflectionRead();
            ReflectionScreen.open(context);
          },
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: context.isDark ? t.primarySoft : AppColors.limeNeon, borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.auto_stories_outlined, color: context.isDark ? context.cs.primary : AppColors.ink, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('REFLEXÃO DO DIA  ·  ${r.theme.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: appFont, fontSize: 10.5, letterSpacing: 1.3, fontWeight: FontWeight.w800, color: context.cs.primary)),
                const SizedBox(height: 3),
                Text(r.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: readingFont, fontSize: 17, height: 1.25, fontWeight: FontWeight.w600, color: context.cs.onSurface)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: t.ink3),
          ]),
        ),
      ),
    );
  }
}

/// Atalhos que só aparecem quando fazem sentido (uso eventual, estoque).
class _Shortcuts extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final prn = app.meds.where((m) => m.isPrn && m.status == MedStatus.active).toList();
    final low = app.meds.where((m) => m.stockEnabled && m.status != MedStatus.ended && m.stockQty <= m.stockMin).toList();
    if (prn.isEmpty && low.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        if (prn.isNotEmpty)
          Expanded(
            child: _MiniCard(
              icon: Icons.back_hand_rounded,
              color: AppColors.info,
              title: 'Uso eventual',
              text: prn.length == 1 ? prn.first.name : '${prn.length} remédios',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrnScreen())),
            ),
          ),
        if (prn.isNotEmpty && low.isNotEmpty) const SizedBox(width: 10),
        if (low.isNotEmpty)
          Expanded(
            child: _MiniCard(
              icon: Icons.inventory_2_rounded,
              color: AppColors.pending,
              title: 'Estoque baixo',
              text: low.length == 1 ? low.first.name : '${low.length} remédios',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StockScreen())),
            ),
          ),
      ]),
    );
  }
}

class _MiniCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final VoidCallback onTap;
  const _MiniCard({required this.icon, required this.color, required this.title, required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.labelMedium),
              Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall),
            ]),
          ),
        ]),
      );
}

class _Welcome extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Panel(
          padding: const EdgeInsets.all(8),
          child: EmptyState(
            icon: Icons.medication_rounded,
            title: 'Vamos cadastrar o primeiro remédio?',
            message: 'Leva menos de um minuto. Depois é só aguardar o alarme no horário.',
            action: FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicationFormScreen())),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Cadastrar remédio'),
            ),
          ),
        ),
      );
}

/// Fundo da tela Hoje. No tema claro: degradê pérola que desce para limão e,
/// sem a paisagem, um brilho limão no canto de cima. No escuro, nada muda.
class _HomeBackdrop extends StatelessWidget {
  final Widget child;
  const _HomeBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    if (context.isDark) return child;
    final landscape = context.select<AppState, bool>((a) => a.settings.landscape);
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.homeGradient),
      child: landscape
          ? child
          : DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(1.1, -1.05),
                  radius: 1.15,
                  colors: [Color(0xCCDDF98E), Color(0x33E6F7B8), Color(0x00F0F1EC)],
                  stops: [0, 0.45, 1],
                ),
              ),
              child: child,
            ),
    );
  }
}

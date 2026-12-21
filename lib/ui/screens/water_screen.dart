import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../services/system_bridge.dart';
import '../../services/water_service.dart';
import '../widgets/common.dart';
import '../widgets/time_input.dart';
import '../widgets/water_glass.dart';

/// Frase do dia conforme o progresso (muda ao longo do dia).
String waterMood(double f, int total) {
  if (total == 0) return 'Copo vazio. Que tal começar agora? 🌅';
  if (f >= 1) return 'Meta batida! Seu corpo agradece 🏆';
  if (f >= 0.75) return 'Reta final! Falta bem pouquinho 🎯';
  if (f >= 0.5) return 'Passou da metade. Segue firme 💪';
  if (f >= 0.25) return 'Bom ritmo! Continue bebendo aos poucos 💧';
  return 'Começou bem. Cada gole conta ✨';
}

const _cheers = ['Boa! 💦', 'Isso aí! 💧', 'Mandou bem! 🙌', 'Hidratado! ✨', 'Show! 🥤', 'Arrasou! 💪'];

/// Tela da água: copo vivo, registro rápido, sequência, semana e lembretes.
class WaterScreen extends StatefulWidget {
  const WaterScreen({super.key});

  @override
  State<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends State<WaterScreen> {
  final store = WaterStore.instance;
  int _drops = 0;
  bool _party = false;
  bool _channelOk = true;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
    _sub = store.goalReached.stream.listen((_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _party = true);
    });
    _checkChannel();
  }

  Future<void> _checkChannel() async {
    final ok = await store.channelAllowed();
    if (mounted && ok != _channelOk) setState(() => _channelOk = ok);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _add(int ml) async {
    HapticFeedback.mediumImpact();
    setState(() => _drops++);
    await store.addSip(ml);
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: Text('${_cheers[_drops % _cheers.length]} +${fmtMl(ml)}'),
      duration: const Duration(seconds: 3),
      action: SnackBarAction(label: 'Desfazer', onPressed: () => store.undoLast()),
    ));
  }

  Future<void> _custom() async {
    final ml = await showDialog<int>(context: context, builder: (_) => _CustomAmountDialog(initial: store.settings.cupMl));
    if (ml != null && ml > 0) await _add(ml);
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final total = store.todayTotal;
    final f = store.todayFraction;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: context.isDark ? null : AppColors.glassBg,
      appBar: AppBar(
        title: const Text('Água'),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          _Hero(total: total, goal: s.goalMl, fraction: f, drops: _drops, animate: !reduce),
          const SizedBox(height: 12),
          _QuickAdd(cup: s.cupMl, onAdd: _add, onCustom: _custom),
          const SizedBox(height: 4),
          _Streak(store: store),
          const SectionTitle('Últimos 7 dias'),
          _WeekBars(store: store),
          _TodayLog(store: store),
          SectionTitle('Lembretes', trailing: s.reminders ? const Text('Ligados') : null),
          if (s.reminders && !_channelOk)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                color: AppColors.coral.withValues(alpha: 0.08),
                borderColor: AppColors.coral.withValues(alpha: 0.4),
                onTap: () async {
                  await SystemBridge.openChannelSettings('agua_lembretes_v1');
                  _checkChannel();
                },
                child: Row(children: [
                  const Icon(Icons.notifications_off_rounded, color: AppColors.coral),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Os avisos de água estão desligados no Android. Toque para ligar.', style: context.tt.bodyMedium)),
                ]),
              ),
            ),
          _ReminderSettings(store: store, onChanged: _checkChannel),
          SectionTitle('Meta'),
          _GoalSettings(store: store),
          if (Platform.isAndroid) ...[
            const SectionTitle('Na tela inicial'),
            _WidgetCard(store: store),
          ],
        ]),
        if (_party)
          Positioned.fill(
            child: WaterConfetti(onDone: () {
              if (mounted) setState(() => _party = false);
            }),
          ),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  final int total;
  final int goal;
  final double fraction;
  final int drops;
  final bool animate;
  const _Hero({required this.total, required this.goal, required this.fraction, required this.drops, required this.animate});

  @override
  Widget build(BuildContext context) {
    final pct = (fraction * 100).round();
    final done = fraction >= 1;
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Row(children: [
        Semantics(
          label: 'Copo com $pct por cento da meta',
          child: WaterGlass(fraction: fraction, width: 118, height: 158, drops: drops, animate: animate),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: done ? AppColors.limeNeon : WaterColors.light.withValues(alpha: context.isDark ? 0.25 : 0.3),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(done ? 'META BATIDA' : '$pct% DA META',
                  style: TextStyle(
                      fontFamily: appFont,
                      fontSize: 11.5,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800,
                      color: done ? AppColors.ink : (context.isDark ? Colors.white : WaterColors.ink))),
            ),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: total.toDouble()),
              duration: Duration(milliseconds: animate ? 900 : 0),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(fmtMl(v.round()),
                    style: context.tt.headlineLarge?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
            Text('de ${fmtMl(goal)} hoje', style: context.tt.bodyMedium?.copyWith(color: context.tones.ink2)),
            const SizedBox(height: 10),
            Text(waterMood(fraction, total), style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (!done && total > 0) ...[
              const SizedBox(height: 4),
              Text('Faltam ${fmtMl(math.max(0, goal - total))}', style: context.tt.bodySmall),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  final int cup;
  final ValueChanged<int> onAdd;
  final VoidCallback onCustom;
  const _QuickAdd({required this.cup, required this.onAdd, required this.onCustom});

  @override
  Widget build(BuildContext context) {
    final big = cup >= 500 ? cup * 2 : 500;
    return Row(children: [
      Expanded(
        flex: 5,
        child: _AddButton(
          key: const Key('agua-copo'),
          icon: Icons.local_drink_rounded,
          label: '+${fmtMl(cup)}',
          hint: 'Copo',
          primary: true,
          onTap: () => onAdd(cup),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 5,
        child: _AddButton(icon: Icons.water_rounded, label: '+${fmtMl(big)}', hint: 'Garrafinha', onTap: () => onAdd(big)),
      ),
      const SizedBox(width: 10),
      Expanded(flex: 3, child: _AddButton(icon: Icons.tune_rounded, label: 'Outro', hint: 'Valor', onTap: onCustom)),
    ]);
  }
}

class _AddButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final bool primary;
  final VoidCallback onTap;
  const _AddButton({super.key, required this.icon, required this.label, required this.hint, required this.onTap, this.primary = false});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final bg = primary ? (dark ? AppColors.lime : AppColors.ink) : (dark ? context.cs.surface : Colors.white);
    final fg = primary ? (dark ? AppColors.ink : AppColors.limeNeon) : context.cs.onSurface;
    return Semantics(
      button: true,
      label: '$hint, $label',
      excludeSemantics: true,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(22),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            height: 76,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: primary ? Colors.transparent : (dark ? context.tones.line : Colors.white)),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: fg, size: 24),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: TextStyle(fontFamily: appFont, fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Streak extends StatelessWidget {
  final WaterStore store;
  const _Streak({required this.store});

  @override
  Widget build(BuildContext context) {
    final streak = store.streak;
    final days = store.goalDays;
    final level = WaterLevel.of(days);
    final next = WaterLevel.next(days);
    final toNext = next == null ? 1.0 : (days - level.fromDays) / (next.fromDays - level.fromDays);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        Expanded(
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('🔥', style: TextStyle(fontSize: streak > 0 ? 26 : 22, color: streak > 0 ? null : context.tones.ink3)),
              const SizedBox(height: 6),
              Text(streak == 1 ? '1 dia' : '$streak dias', style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(streak > 0 ? 'seguidos na meta' : 'Bata a meta hoje e comece', style: context.tt.bodySmall),
              const SizedBox(height: 4),
              Text('Recorde: ${store.bestStreak}', style: context.tt.labelSmall),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(level.emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(height: 6),
              Text('Nível ${level.name}', style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(next == null ? 'Nível máximo!' : 'Faltam ${next.fromDays - days} ${next.fromDays - days == 1 ? 'dia' : 'dias'} de meta para ${next.name}',
                  style: context.tt.bodySmall),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: toNext.clamp(0, 1).toDouble(),
                  minHeight: 7,
                  backgroundColor: context.tones.surface2,
                  color: context.isDark ? AppColors.lime : AppColors.ink,
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _WeekBars extends StatelessWidget {
  final WaterStore store;
  const _WeekBars({required this.store});

  static const _wd = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final goal = store.settings.goalMl;
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final totals = [for (final d in days) store.totalOn(d)];
    final top = math.max(goal * 1.25, totals.fold<int>(0, math.max).toDouble());
    const h = 120.0;
    final goalY = h * (1 - goal / top);
    final hit = totals.where((t) => t >= goal).length;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(hit == 0 ? 'Nenhum dia na meta ainda' : '$hit de 7 dias na meta', style: context.tt.titleSmall),
        const SizedBox(height: 12),
        SizedBox(
          height: h,
          child: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: goalY,
              child: Row(children: [
                Expanded(child: Container(height: 1.5, color: context.tones.ink3.withValues(alpha: 0.5))),
                const SizedBox(width: 4),
                Text('meta', style: context.tt.labelSmall),
              ]),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: totals[i] / top),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => Container(
                        height: math.max(6, h * v),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: totals[i] >= goal
                              ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [WaterColors.light, WaterColors.deep])
                              : null,
                          color: totals[i] >= goal ? null : (i == 6 ? WaterColors.light.withValues(alpha: 0.7) : context.tones.surface2),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(i == 6 ? 'hoje' : _wd[days[i].weekday - 1],
                  textAlign: TextAlign.center,
                  style: context.tt.labelSmall?.copyWith(
                    color: i == 6 ? context.cs.onSurface : context.tones.ink3,
                    fontWeight: i == 6 ? FontWeight.w800 : null,
                  )),
            ),
        ]),
      ]),
    );
  }
}

class _TodayLog extends StatelessWidget {
  final WaterStore store;
  const _TodayLog({required this.store});

  @override
  Widget build(BuildContext context) {
    final sips = store.sipsOn(DateTime.now()).reversed.toList();
    if (sips.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('Hoje', trailing: Text(sips.length == 1 ? '1 registro' : '${sips.length} registros')),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final s in sips.take(12))
            ListTile(
              dense: true,
              leading: const Icon(Icons.water_drop_rounded, color: WaterColors.deep),
              title: Text('+${fmtMl(s.ml)}', style: context.tt.titleSmall),
              subtitle: Text(hm(s.at.hour, s.at.minute)),
              trailing: IconButton(
                tooltip: 'Apagar',
                icon: Icon(Icons.close_rounded, color: context.tones.ink3),
                onPressed: () => store.removeSip(s),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _ReminderSettings extends StatelessWidget {
  final WaterStore store;
  final VoidCallback onChanged;
  const _ReminderSettings({required this.store, required this.onChanged});

  String _interval(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min');

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    TimeOfDay tod(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(children: [
        SwitchTile(
          icon: Icons.notifications_active_rounded,
          color: WaterColors.deep,
          title: 'Lembrar de beber água',
          subtitle: s.reminders
              ? 'A cada ${_interval(s.intervalMin)}, das ${hm(s.startMin ~/ 60, s.startMin % 60)} às ${hm(s.endMin ~/ 60, s.endMin % 60)}'
              : 'Avisos com botões para registrar sem abrir o app',
          value: s.reminders,
          onChanged: (v) async {
            await store.updateSettings(s.copyWith(reminders: v));
            onChanged();
          },
        ),
        if (s.reminders) ...[
          Divider(indent: 64, height: 1, color: context.tones.line),
          SettingsTile(
            icon: Icons.timelapse_rounded,
            color: WaterColors.deep,
            title: 'Intervalo',
            subtitle: 'A cada ${_interval(s.intervalMin)} (conta a partir do último copo)',
            onTap: () async {
              final v = await showModalBottomSheet<int>(
                context: context,
                showDragHandle: true,
                builder: (c) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final m in const [30, 45, 60, 90, 120, 180])
                      ListTile(
                        title: Text('A cada ${_interval(m)}'),
                        trailing: m == s.intervalMin ? const Icon(Icons.check_rounded) : null,
                        onTap: () => Navigator.pop(c, m),
                      ),
                  ]),
                ),
              );
              if (v != null) await store.updateSettings(store.settings.copyWith(intervalMin: v));
            },
          ),
          Divider(indent: 64, height: 1, color: context.tones.line),
          SettingsTile(
            icon: Icons.wb_twilight_rounded,
            color: WaterColors.deep,
            title: 'Começar às',
            subtitle: hm(s.startMin ~/ 60, s.startMin % 60),
            onTap: () async {
              final t = await askTime(context, initial: tod(s.startMin), title: 'Primeiro lembrete');
              if (t != null) await store.updateSettings(store.settings.copyWith(startMin: t.hour * 60 + t.minute));
            },
          ),
          Divider(indent: 64, height: 1, color: context.tones.line),
          SettingsTile(
            icon: Icons.nights_stay_rounded,
            color: WaterColors.deep,
            title: 'Parar às',
            subtitle: hm(s.endMin ~/ 60, s.endMin % 60),
            onTap: () async {
              final t = await askTime(context, initial: tod(s.endMin), title: 'Último lembrete');
              if (t != null) await store.updateSettings(store.settings.copyWith(endMin: t.hour * 60 + t.minute));
            },
          ),
          Divider(indent: 64, height: 1, color: context.tones.line),
          SettingsTile(
            icon: Icons.visibility_rounded,
            color: WaterColors.deep,
            title: 'Ver como chega o aviso',
            subtitle: 'Mostra um lembrete agora, com os botões',
            onTap: () async {
              await store.testReminder();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Lembrete enviado. Puxe a barra de notificações para ver.')),
                );
              }
            },
          ),
        ],
      ]),
    );
  }
}

class _GoalSettings extends StatelessWidget {
  final WaterStore store;
  const _GoalSettings({required this.store});

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(children: [
        SettingsTile(
          icon: Icons.flag_rounded,
          color: WaterColors.deep,
          title: 'Meta diária',
          subtitle: fmtMl(s.goalMl),
          onTap: () async {
            final v = await showDialog<int>(context: context, builder: (_) => _GoalDialog(initial: s.goalMl));
            if (v != null) await store.updateSettings(store.settings.copyWith(goalMl: v));
          },
        ),
        Divider(indent: 64, height: 1, color: context.tones.line),
        SettingsTile(
          icon: Icons.local_drink_rounded,
          color: WaterColors.deep,
          title: 'Tamanho do seu copo',
          subtitle: fmtMl(s.cupMl),
          onTap: () async {
            final v = await showModalBottomSheet<int>(
              context: context,
              showDragHandle: true,
              builder: (c) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final m in const [150, 200, 250, 300, 350, 500])
                    ListTile(
                      title: Text(fmtMl(m)),
                      trailing: m == s.cupMl ? const Icon(Icons.check_rounded) : null,
                      onTap: () => Navigator.pop(c, m),
                    ),
                ]),
              ),
            );
            if (v != null) await store.updateSettings(store.settings.copyWith(cupMl: v));
          },
        ),
        Divider(indent: 64, height: 1, color: context.tones.line),
        SwitchTile(
          icon: Icons.home_rounded,
          color: WaterColors.deep,
          title: 'Mostrar na tela Hoje',
          value: s.showOnHome,
          onChanged: (v) => store.updateSettings(s.copyWith(showOnHome: v)),
        ),
      ]),
    );
  }
}

/// Convite para pôr o widget da água na tela inicial do celular.
class _WidgetCard extends StatefulWidget {
  final WaterStore store;
  const _WidgetCard({required this.store});

  @override
  State<_WidgetCard> createState() => _WidgetCardState();
}

class _WidgetCardState extends State<_WidgetCard> with WidgetsBindingObserver {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final n = await widget.store.widgetCount();
    if (mounted) setState(() => _count = n);
  }

  Future<void> _pin() async {
    final ok = await widget.store.pinWidget();
    if (!mounted) return;
    if (!ok) {
      showSnack(context, 'Segure num espaço vazio da tela inicial › Widgets › Meu Remédio › "Água do dia".');
    }
    // O launcher confirma num aviso dele; ao voltar, a contagem atualiza.
    Future.delayed(const Duration(seconds: 2), _refresh);
  }

  @override
  Widget build(BuildContext context) {
    final has = _count > 0;
    return Panel(
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: WaterColors.deep.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
          child: Icon(has ? Icons.check_circle_rounded : Icons.widgets_rounded, color: WaterColors.deep, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(has ? 'Widget na tela inicial' : 'Widget "Água do dia"', style: context.tt.titleSmall),
            const SizedBox(height: 2),
            Text(
              has
                  ? 'Registre goles direto da tela inicial, sem abrir o app.'
                  : 'Seu copo na tela inicial: veja o progresso e registre um gole com um toque.',
              style: context.tt.bodySmall?.copyWith(color: context.tones.ink2),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        has ? TextButton(onPressed: _pin, child: const Text('Outro')) : FilledButton(onPressed: _pin, child: const Text('Adicionar')),
      ]),
    );
  }
}

class _GoalDialog extends StatefulWidget {
  final int initial;
  const _GoalDialog({required this.initial});

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late double _v = widget.initial.toDouble();
  final _kg = TextEditingController();

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Meta diária'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(fmtMl(_v.round()), textAlign: TextAlign.center, style: context.tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          Slider(
            value: _v,
            min: 1000,
            max: 4500,
            divisions: 35,
            label: fmtMl(_v.round()),
            onChanged: (v) => setState(() => _v = v),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _kg,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            decoration: const InputDecoration(
              labelText: 'Calcular pelo peso (kg)',
              helperText: 'Regra comum: 35 ml por kg',
              border: OutlineInputBorder(),
            ),
            onChanged: (t) {
              final kg = int.tryParse(t);
              if (kg != null && kg >= 25 && kg <= 200) {
                setState(() => _v = ((kg * 35 / 100).round() * 100).clamp(1000, 4500).toDouble());
              }
            },
          ),
          const SizedBox(height: 8),
          Text('Quem tem problema nos rins ou no coração deve combinar a quantidade com o médico.', style: context.tt.bodySmall),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, _v.round()), child: const Text('Salvar')),
        ],
      );
}

class _CustomAmountDialog extends StatefulWidget {
  final int initial;
  const _CustomAmountDialog({required this.initial});

  @override
  State<_CustomAmountDialog> createState() => _CustomAmountDialogState();
}

class _CustomAmountDialogState extends State<_CustomAmountDialog> {
  late final _c = TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final v = int.tryParse(_c.text);
    if (v == null || v <= 0 || v > 3000) return;
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Quanto você bebeu?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(suffixText: 'ml', border: OutlineInputBorder()),
            onSubmitted: (_) => _ok(),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final m in const [100, 200, 300, 600, 1000])
              ActionChip(label: Text(fmtMl(m)), onPressed: () => Navigator.pop(context, m)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: _ok, child: const Text('Registrar')),
        ],
      );
}

/// Cartão da água na tela Hoje: copo vivo pequeno, progresso e +1 copo.
class WaterHomeCard extends StatefulWidget {
  const WaterHomeCard({super.key});

  @override
  State<WaterHomeCard> createState() => _WaterHomeCardState();
}

class _WaterHomeCardState extends State<WaterHomeCard> {
  final store = WaterStore.instance;
  int _drops = 0;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    if (!s.showOnHome) return const SizedBox.shrink();
    final total = store.todayTotal;
    final f = store.todayFraction;
    final streak = store.streak;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WaterScreen())),
        child: Row(children: [
          WaterGlass(fraction: f, width: 40, height: 54, drops: _drops, animate: !reduce, ambient: false),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text('Água hoje', style: context.tt.labelMedium)),
                if (streak > 0) ...[
                  const SizedBox(width: 6),
                  Text('🔥 $streak', style: context.tt.labelMedium),
                ],
              ]),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('${fmtMl(total)} de ${fmtMl(s.goalMl, short: true)}',
                    style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: f),
                  duration: Duration(milliseconds: reduce ? 0 : 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 7,
                    backgroundColor: context.tones.surface2,
                    color: f >= 1 ? (context.isDark ? AppColors.lime : AppColors.limeInk) : WaterColors.deep,
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: 'Registrar um copo de ${fmtMl(s.cupMl)}',
            excludeSemantics: true,
            child: Material(
              color: context.isDark ? AppColors.lime : AppColors.ink,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  setState(() => _drops++);
                  await store.addSip(s.cupMl);
                  if (!context.mounted) return;
                  final m = ScaffoldMessenger.of(context);
                  m.hideCurrentSnackBar();
                  m.showSnackBar(SnackBar(
                    content: Text(store.todayFraction >= 1 && f < 1
                        ? 'Meta de água batida! 🏆'
                        : '${_cheers[_drops % _cheers.length]} +${fmtMl(s.cupMl)}'),
                    duration: const Duration(seconds: 3),
                    action: SnackBarAction(label: 'Desfazer', onPressed: () => store.undoLast()),
                  ));
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Text('+${s.cupMl}',
                      style: TextStyle(
                        fontFamily: appFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: context.isDark ? AppColors.ink : AppColors.limeNeon,
                      )),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

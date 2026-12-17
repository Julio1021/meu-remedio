import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/schedule_engine.dart';
import '../../services/notification_service.dart';
import '../../services/system_bridge.dart';
import '../../state/app_state.dart';
import '../widgets/celebration.dart';
import '../widgets/common.dart';

/// Tela de alarme da dose: abre ao tocar na notificação ou, com a tela
/// bloqueada, em tela cheia por cima do bloqueio. Mostra todas as doses
/// daquele horário e permite responder com um toque.
class DoseAlarmScreen extends StatefulWidget {
  final DosePayload payload;
  const DoseAlarmScreen({super.key, required this.payload});

  @override
  State<DoseAlarmScreen> createState() => _DoseAlarmScreenState();
}

enum _Done { none, taken, snoozed, skipped }

class _DoseAlarmScreenState extends State<DoseAlarmScreen> {
  List<DoseView> _doses = [];
  String? _profileName;
  bool _loading = true;
  bool _busy = false;
  bool _overLock = false;
  _Done _done = _Done.none;
  String _doneText = '';
  late Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    unawaited(_init());
  }

  Future<void> _init() async {
    _overLock = await SystemBridge.wasLockedAtAlarm() || await SystemBridge.isKeyguardLocked();
    await SystemBridge.setShowOverLockScreen(true);
    await _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final app = context.read<AppState>();
    final p = widget.payload;
    if (p.isTest) {
      setState(() {
        _doses = [
          DoseView(
            med: Medication(id: DosePayload.testMedId, profileId: 0, name: 'Teste de lembrete', color: 0xFF0E7C66),
            scheduledAt: DateTime.now(),
            record: null,
            status: DoseStatus.next,
          ),
        ];
        _loading = false;
      });
      return;
    }
    final med = await app.db.medication(p.medId);
    if (med == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final profiles = app.profiles;
    if (profiles.length > 1) {
      _profileName = profiles.where((x) => x.id == med.profileId).firstOrNull?.name;
    }
    final from = p.scheduledAt.subtract(const Duration(minutes: 10));
    final to = p.scheduledAt.add(const Duration(minutes: 11));
    final all = await app.dosesBetween(from, to, profileId: med.profileId);
    final list = all.where((d) => d.med.id == p.medId && dtKey(d.scheduledAt) == dtKey(p.scheduledAt)).toList();
    if (list.isEmpty) {
      list.add(DoseView(med: med, scheduledAt: p.scheduledAt, record: null, status: DoseStatus.late));
    }
    for (final d in all) {
      if (d.isOpen && !list.any((x) => x.key == d.key)) list.add(d);
    }
    if (!mounted) return;
    setState(() {
      _doses = list;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    unawaited(SystemBridge.setShowOverLockScreen(false));
    super.dispose();
  }

  List<DoseView> get _open => _doses.where((d) => d.isOpen).toList();

  Future<void> _finish(_Done kind, String text) async {
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() {
      _done = kind;
      _doneText = text;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (_overLock) await SystemBridge.moveToBack();
    if (nav.canPop()) nav.pop();
  }

  /// Fecha sem responder: com a tela bloqueada, volta para o bloqueio.
  Future<void> _close() async {
    final nav = Navigator.of(context);
    if (_overLock) await SystemBridge.moveToBack();
    if (nav.canPop()) nav.pop();
  }

  Future<void> _takeAll() async {
    if (_busy) return;
    if (widget.payload.isTest) {
      await context.read<AppState>().notifications.plugin.cancel(NotificationService.testId);
      return _finish(_Done.taken, 'O alarme funciona!');
    }
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    final open = _open;
    HapticFeedback.mediumImpact();
    final ok = await _guard(() async {
      for (final d in open) {
        await app.takeDose(d.med.id!, d.scheduledAt);
      }
    });
    if (!ok) return;
    if (app.settings.phrases) {
      // A frase aparece por cima da tela de alarme; depois volta ao bloqueio.
      final phrase = await app.nextPhrase();
      final reflection = await app.reflectionToOffer();
      await showCelebration(nav,
          phrase: phrase,
          reflection: reflection,
          onReflectionOpened: app.markReflectionRead,
          headline: open.length > 1 ? '${open.length} doses registradas' : 'Dose registrada',
          detail: open.map((d) => d.med.displayName).join(' • '),
          reduceMotion: app.settings.reduceMotion);
      if (!mounted) return;
      if (_overLock) await SystemBridge.moveToBack();
      if (nav.canPop()) nav.pop();
      return;
    }
    await _finish(_Done.taken, open.length > 1 ? '${open.length} doses registradas' : 'Dose registrada');
  }

  Future<void> _takeOne(DoseView d) async {
    final app = context.read<AppState>();
    HapticFeedback.lightImpact();
    await app.takeDose(d.med.id!, d.scheduledAt);
    await _load();
    if (_open.isEmpty) await _finish(_Done.taken, 'Tudo registrado');
  }

  /// Roda uma gravação; se falhar, libera os botões e avisa (em vez de
  /// deixar a tela travada).
  Future<bool> _guard(Future<void> Function() work) async {
    try {
      await work();
      return true;
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Não consegui registrar. Tente de novo.')));
      }
      return false;
    }
  }

  Future<void> _snooze(int minutes) async {
    if (_busy) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    DateTime? until;
    final ok = await _guard(() async {
      for (final d in _open) {
        until = await app.snoozeDose(d.med.id!, d.scheduledAt, minutes);
      }
    });
    if (!ok) return;
    final u = until;
    await _finish(_Done.snoozed, u == null ? 'Adiado' : 'Vou lembrar às ${fmtTime(u)}');
  }

  Future<void> _skip() async {
    final ok = await confirmDialog(context,
        title: 'Não vai tomar agora?',
        message: 'A dose fica registrada como "não tomada" no histórico. Você pode desfazer depois.',
        confirm: 'Não vou tomar');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final ok2 = await _guard(() async {
      for (final d in _open) {
        await app.skipDose(d.med.id!, d.scheduledAt);
      }
    });
    if (!ok2) return;
    await _finish(_Done.skipped, 'Registrado como não tomado');
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final late = open.isNotEmpty && _now.isAfter(widget.payload.scheduledAt.add(const Duration(minutes: 15)));
    // Com fonte muito grande o relógio e os botões não cabem: limita a 130%.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: true,
        child: Scaffold(
          backgroundColor: AppColors.primaryDark,
          body: Container(
            decoration: const BoxDecoration(gradient: AppColors.alarmGradient),
            child: SafeArea(
              child: _done != _Done.none
                  ? _DoneView(kind: _done, text: _doneText)
                  : Column(children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                        child: Row(children: [
                          IconButton(
                            tooltip: 'Fechar',
                            onPressed: _close,
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                          ),
                          const Spacer(),
                          if (_profileName != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                              child: Text('Para: $_profileName',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontFamily: appFont)),
                            ),
                          const SizedBox(width: 8),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      Text(late ? 'DOSE ATRASADA' : 'HORA DO REMÉDIO',
                          style: TextStyle(
                            fontFamily: appFont,
                            color: late ? const Color(0xFFFFC56B) : const Color(0xFF8FE9CF),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.2,
                            fontSize: 13,
                          )),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(fmtTime(_now),
                          style: const TextStyle(
                            fontFamily: appFont,
                            color: Colors.white,
                            fontSize: 76,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -3,
                            height: 1.05,
                            fontFeatures: [FontFeature.tabularFigures()],
                          )),
                      ),
                      Text(fmtLongDate(_now),
                          style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.75), fontWeight: FontWeight.w600)),
                      const SizedBox(height: 18),
                      Expanded(
                        child: _loading
                            ? const Center(child: CircularProgressIndicator(color: Colors.white))
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                                children: [
                                  for (final d in _doses) _AlarmDoseCard(dose: d, onTake: open.length > 1 ? () => _takeOne(d) : null),
                                ],
                              ),
                      ),
                      if (!_loading && open.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                          child: Column(children: [
                            SizedBox(
                              width: double.infinity,
                              height: 68,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primaryDark,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                                  textStyle: const TextStyle(fontFamily: appFont, fontSize: 20, fontWeight: FontWeight.w800),
                                ),
                                onPressed: _busy ? null : _takeAll,
                                icon: const Icon(Icons.check_rounded, size: 30),
                                label: Text(widget.payload.isTest ? 'Funcionou!' : (open.length > 1 ? 'Tomei as ${open.length}' : 'Tomei')),
                              ),
                            ),
                            if (!widget.payload.isTest) ...[
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(child: _GhostButton(label: 'Adiar ${context.read<AppState>().settings.snoozeMinutes} min', icon: Icons.snooze_rounded, onTap: _busy ? null : () => _snooze(context.read<AppState>().settings.snoozeMinutes))),
                              const SizedBox(width: 10),
                              Expanded(child: _GhostButton(label: 'Adiar 30 min', icon: Icons.more_time_rounded, onTap: _busy ? null : () => _snooze(30))),
                            ]),
                            TextButton(
                              onPressed: _busy ? null : _skip,
                              child: Text('Não vou tomar agora',
                                  style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.8), fontWeight: FontWeight.w700)),
                            ),
                            ],
                          ]),
                        )
                      else if (!_loading)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                          child: SizedBox(
                            width: double.infinity,
                            height: 60,
                            child: FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                              onPressed: _close,
                              child: const Text('Tudo certo — fechar'),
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
}

class _AlarmDoseCard extends StatelessWidget {
  final DoseView dose;
  final VoidCallback? onTake;
  const _AlarmDoseCard({required this.dose, this.onTake});

  @override
  Widget build(BuildContext context) {
    final d = dose;
    final notes = [d.med.instructions, d.med.foodNote].whereType<String>().where((x) => x.trim().isNotEmpty).join(' • ');
    final closed = !d.isOpen;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: closed ? 0.06 : 0.12),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Icon(iconForForm(d.med.form), color: Color(d.med.color), size: 30),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.med.displayName,
                style: const TextStyle(fontFamily: appFont, color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.2)),
            const SizedBox(height: 3),
            Text('${d.med.doseDescription} • ${fmtTime(d.scheduledAt)}',
                style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.85), fontSize: 15, fontWeight: FontWeight.w600)),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(notes, style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5, fontWeight: FontWeight.w500)),
            ],
            if (closed) ...[
              const SizedBox(height: 6),
              Text(doseStatusLabels[d.status]!,
                  style: const TextStyle(fontFamily: appFont, color: Color(0xFF8FE9CF), fontWeight: FontWeight.w800)),
            ],
          ]),
        ),
        if (onTake != null && !closed)
          IconButton.filled(
            tooltip: 'Tomei este',
            style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark, minimumSize: const Size(48, 48)),
            onPressed: onTake,
            icon: const Icon(Icons.check_rounded),
          ),
      ]),
    );
  }
}

class _GhostButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _GhostButton({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.4), width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            textStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w800, fontSize: 15),
          ),
          onPressed: onTap,
          icon: Icon(icon, size: 20),
          label: FittedBox(child: Text(label)),
        ),
      );
}

class _DoneView extends StatelessWidget {
  final _Done kind;
  final String text;
  const _DoneView({required this.kind, required this.text});

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      _Done.taken => Icons.check_rounded,
      _Done.snoozed => Icons.snooze_rounded,
      _ => Icons.do_not_disturb_on_rounded,
    };
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 120,
            height: 120,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Icon(icon, size: 70, color: AppColors.primary),
          ),
          const SizedBox(height: 22),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: appFont, color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

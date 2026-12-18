import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/settings.dart';
import '../../services/native_alarms.dart';
import '../../services/notification_service.dart';
import '../../services/reliability.dart';
import '../../services/system_bridge.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

/// "Garantia dos lembretes": confere tudo que o Android exige para o
/// alarme tocar no horário e oferece o ajuste com um toque.
class ReliabilityScreen extends StatefulWidget {
  const ReliabilityScreen({super.key});

  @override
  State<ReliabilityScreen> createState() => _ReliabilityScreenState();
}

class _ReliabilityScreenState extends State<ReliabilityScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AppState>().checkReliability());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Ao voltar das telas de configuração do Android, confere de novo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<AppState>().checkReliability();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final r = app.reliability;
    final s = app.settings;
    void set(AppSettings s2) => app.updateSettings(s2, reschedule: true);

    return Scaffold(
      appBar: AppBar(title: const Text('Garantia dos lembretes')),
      body: RefreshIndicator(
        onRefresh: () => app.checkReliability(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
          _Summary(report: r),
          const SectionTitle('Checklist do aparelho'),
          ReliabilityChecklist(report: r),
          if (r?.vendorTip != null) ...[
            const SizedBox(height: 10),
            Panel(
              color: context.tones.surface2,
              borderColor: Colors.transparent,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.tips_and_updates_rounded, color: context.cs.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r!.vendorTip!, style: context.tt.bodyMedium)),
                ]),
                if (r.hasAutoStartScreen) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('abrir-inicializacao'),
                    onPressed: () => SystemBridge.openAutoStart(),
                    icon: const Icon(Icons.power_settings_new_rounded),
                    label: const Text('Abrir inicialização automática'),
                  ),
                ],
              ]),
            ),
          ],
          if (r != null && r.exits.isNotEmpty) ...[
            const SectionTitle('Como o app foi fechado'),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('O que o Android registrou nas últimas vezes em que o Meu Remédio foi encerrado:',
                    style: context.tt.bodySmall?.copyWith(color: context.tones.ink2)),
                const SizedBox(height: 8),
                for (final e in r.exits.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(e.wipesAlarms ? Icons.error_rounded : Icons.circle,
                          size: e.wipesAlarms ? 18 : 8, color: e.wipesAlarms ? AppColors.coral : context.tones.ink3),
                      SizedBox(width: e.wipesAlarms ? 8 : 13),
                      Expanded(
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: '${fmtDate(e.at)} ${fmtTime(e.at)}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: e.label),
                        ]), style: context.tt.bodyMedium),
                      ),
                    ]),
                  ),
              ]),
            ),
          ],
          const SectionTitle('Testes'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Teste com o app fechado', style: context.tt.titleMedium),
              const SizedBox(height: 4),
              Text('Toque abaixo, feche o app e bloqueie a tela. Em 1 minuto o alarme deve tocar, igual a uma dose de verdade.',
                  style: context.tt.bodyMedium?.copyWith(color: context.tones.ink2)),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  final at = await app.notifications.scheduleTest(app.settings, minutes: 1);
                  if (context.mounted) showSnack(context, 'Alarme de teste às ${fmtTime(at)}. Pode fechar o app.');
                },
                icon: const Icon(Icons.alarm_add_rounded),
                label: const Text('Testar em 1 minuto'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final r = await app.notifications.runTest(app.settings);
                  if (context.mounted) await _showTestResult(context, app, r);
                },
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Testar agora'),
              ),
            ]),
          ),
          const SectionTitle('Como o lembrete toca'),
          SettingsGroup(children: [
            if (Platform.isAndroid)
              SwitchTile(
                icon: Icons.shield_moon_rounded,
                title: 'Proteção com a tela desligada',
                subtitle: 'Mantém o app ativo para o celular não bloquear os lembretes. Fica um aviso discreto "Lembretes protegidos".',
                value: s.guardian,
                onChanged: (v) => set(s.copyWith(guardian: v)),
              ),
            SwitchTile(
              icon: Icons.alarm_rounded,
              title: 'Som de alarme',
              subtitle: 'Toca mesmo com o celular no silencioso',
              value: s.alarmSound,
              onChanged: (v) => set(s.copyWith(alarmSound: v)),
            ),
            SwitchTile(
              icon: Icons.fullscreen_rounded,
              title: 'Tela de alarme',
              subtitle: 'Acende a tela e mostra a dose por cima do bloqueio',
              value: s.fullScreen,
              onChanged: (v) => set(s.copyWith(fullScreen: v)),
            ),
            SwitchTile(
              icon: Icons.push_pin_rounded,
              title: 'Aviso fixo',
              subtitle: 'Só sai da tela com TOMEI ou ADIAR',
              value: s.persistent,
              onChanged: (v) => set(s.copyWith(persistent: v)),
            ),
            SwitchTile(
              icon: Icons.repeat_rounded,
              title: 'Som contínuo',
              subtitle: 'Repete o som até você responder',
              value: s.insistent,
              onChanged: (v) => set(s.copyWith(insistent: v)),
            ),
            SwitchTile(
              icon: Icons.vibration_rounded,
              title: 'Vibrar',
              value: s.vibration,
              onChanged: (v) => set(s.copyWith(vibration: v)),
            ),
            SettingsTile(
              icon: Icons.replay_rounded,
              title: 'Se eu não responder',
              subtitle: s.maxRepeats == 0
                  ? 'Não repetir'
                  : 'Repetir ${s.maxRepeats}x, a cada ${s.repeatEveryMinutes} min',
              onTap: () => _repeatSheet(context, app),
            ),
            if (Platform.isAndroid)
              SettingsTile(
                icon: Icons.tune_rounded,
                title: 'Ajustes de notificação do Android',
                subtitle: 'Som e estilo de cada tipo de aviso',
                onTap: SystemBridge.openNotificationSettings,
              ),
          ]),
          if (app.notifications.lastError != null) ...[
            const SectionTitle('Último problema registrado'),
            Panel(
              borderColor: AppColors.pending.withValues(alpha: 0.5),
              child: Text(app.notifications.lastError!, style: context.tt.bodyMedium),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            'Os lembretes são criados no próprio aparelho e funcionam sem internet. Eles continuam após reiniciar o celular '
            'e são renovados sempre que você abre o app ou responde a um lembrete.',
            style: context.tt.bodySmall,
          ),
        ]),
      ),
    );
  }

  Future<void> _repeatSheet(BuildContext context, AppState app) async {
    await showModalBottomSheet(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setL) {
        final s = app.settings;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Se eu não responder', style: c.tt.titleLarge),
              const SizedBox(height: 16),
              Text('Repetir quantas vezes', style: c.tt.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final n in [0, 1, 2, 3])
                  ChoiceChip(
                    label: Text(n == 0 ? 'Nenhuma' : '${n}x'),
                    selected: s.maxRepeats == n,
                    onSelected: (_) async {
                      await app.updateSettings(s.copyWith(maxRepeats: n), reschedule: true);
                      setL(() {});
                    },
                  ),
              ]),
              const SizedBox(height: 16),
              Text('Intervalo entre repetições', style: c.tt.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final m in [5, 10, 15, 30])
                  ChoiceChip(
                    label: Text('$m min'),
                    selected: s.repeatEveryMinutes == m,
                    onSelected: (_) async {
                      await app.updateSettings(s.copyWith(repeatEveryMinutes: m), reschedule: true);
                      setL(() {});
                    },
                  ),
              ]),
            ]),
          ),
        );
      }),
    );
  }
}

class _Summary extends StatelessWidget {
  final ReliabilityReport? report;
  const _Summary({required this.report});

  @override
  Widget build(BuildContext context) {
    final r = report;
    final ok = r?.allGood ?? true;
    final color = ok ? AppColors.success : AppColors.coral;
    final next = r?.nextReminder;
    final light = !context.isDark;
    final fg = light ? AppColors.ink : Colors.white;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: light
          // Tema claro: vidro que vira limão (ou coral, se falta ajuste).
          ? glassDecoration(radius: 30, gradient: ok ? AppColors.limeHero : AppColors.coralHero)
          : BoxDecoration(
              gradient: ok ? AppColors.heroGradient : const LinearGradient(colors: [Color(0xFFB8442D), Color(0xFFF06A4D)]),
              borderRadius: BorderRadius.circular(26),
            ),
      child: Row(children: [
        Container(
          width: 60,
          height: 60,
          decoration: light
              ? BoxDecoration(color: ok ? AppColors.ink : Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: const [
                  BoxShadow(color: Color(0x14141A0A), blurRadius: 10, offset: Offset(0, 3)),
                ])
              : BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Icon(ok ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded, color: light && ok ? AppColors.lime : color, size: 34),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r == null ? 'Conferindo…' : (ok ? 'Lembretes protegidos' : (r.problems == 1 ? '1 ajuste pendente' : '${r.problems} ajustes pendentes')),
                style: TextStyle(fontFamily: appFont, color: fg, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              r == null
                  ? ''
                  : (ok
                      ? (next == null
                          ? 'Nenhuma dose futura programada.'
                          : 'Próximo alarme: ${fmtWeekdayShort(next)} ${fmtTime(next)} • ${r.scheduled} ${r.scheduled == 1 ? 'lembrete programado' : 'lembretes programados'}')
                      : 'Resolva os itens abaixo para o alarme nunca falhar.'),
              style: TextStyle(
                  fontFamily: appFont,
                  color: light ? context.tones.ink2 : Colors.white.withValues(alpha: 0.88),
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Lista de verificação reutilizada na apresentação e na tela de garantia.
class ReliabilityChecklist extends StatelessWidget {
  final ReliabilityReport? report;
  const ReliabilityChecklist({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final r = report;
    final items = <Widget>[
      if (r != null && r.recentlyWiped)
        _CheckItem(
          ok: false,
          icon: Icons.alarm_off_rounded,
          title: 'O celular apagou seus lembretes',
          why: 'Em ${fmtDate(r.wipedAt!)} às ${fmtTime(r.wipedAt!)} o celular fechou o app à força e apagou '
              '${r.wipedCount} ${r.wipedCount == 1 ? 'lembrete agendado' : 'lembretes agendados'}: até o app ser aberto de novo, '
              'nada tocaria. Já reativei tudo. Para não se repetir, siga a dica abaixo.',
          action: 'Entendi',
          onFix: () async {
            await NativeAlarms.clearWiped();
            await app.checkReliability();
          },
        ),
      _CheckItem(
        ok: r?.notifications ?? false,
        icon: Icons.notifications_active_rounded,
        title: 'Notificações permitidas',
        why: 'Sem isso nenhum lembrete aparece.',
        action: 'Permitir',
        onFix: () async {
          await app.requestPermissions();
          if (!(app.reliability?.notifications ?? false)) await SystemBridge.openNotificationSettings();
        },
      ),
      if (Platform.isAndroid || r == null) ...[
        _CheckItem(
          ok: r?.exactAlarms ?? false,
          icon: Icons.alarm_on_rounded,
          title: 'Alarmes no horário exato',
          why: 'Garante que o aviso toque no minuto certo.',
          action: 'Permitir',
          onFix: () async {
            await app.notifications.requestExactAlarms();
            await app.checkReliability();
          },
        ),
        _CheckItem(
          ok: r?.batteryUnrestricted ?? false,
          icon: Icons.battery_charging_full_rounded,
          title: 'Bateria sem restrição',
          why: 'Impede que o Android adie ou bloqueie os alarmes para economizar bateria.',
          action: 'Liberar',
          onFix: SystemBridge.requestIgnoreBatteryOptimizations,
        ),
        if (r?.channelProblem != null)
          _CheckItem(
            ok: false,
            icon: Icons.notification_important_rounded,
            title: 'Prioridade dos lembretes',
            why: '${r!.channelProblem!} Deixe com som e aparecendo na tela.',
            action: 'Ajustar',
            onFix: () async {
              await SystemBridge.openChannelSettings(r.channelId ?? '');
            },
          ),
        if (r == null || r.fullScreenWanted)
          _CheckItem(
            ok: r?.fullScreenAllowed ?? false,
            icon: Icons.fullscreen_rounded,
            title: 'Alarme em tela cheia',
            why: 'Permite acender a tela e mostrar a dose sobre o bloqueio.',
            action: 'Permitir',
            onFix: SystemBridge.openFullScreenIntentSettings,
          ),
        if (r != null)
          _CheckItem(
            ok: r.dndAccess,
            warning: true,
            icon: Icons.do_not_disturb_on_rounded,
            title: 'Acesso ao Não perturbe (opcional)',
            why: 'Libere o Meu Remédio na lista do Não perturbe para os lembretes passarem quando ele estiver ligado.',
            action: 'Liberar',
            onFix: SystemBridge.openDndAccessSettings,
          ),
      ],
      if (r?.powerSave ?? false)
        const _CheckItem(
          ok: false,
          warning: true,
          icon: Icons.energy_savings_leaf_rounded,
          title: 'Modo economia de energia ligado',
          why: 'Alguns aparelhos atrasam avisos neste modo. Os alarmes do app costumam funcionar mesmo assim.',
        ),
    ];
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) children.add(Divider(indent: 66, height: 1, color: context.tones.line));
      children.add(items[i]);
    }
    return Panel(padding: EdgeInsets.zero, child: Column(children: children));
  }
}

class _CheckItem extends StatelessWidget {
  final bool ok;
  final bool warning;
  final IconData icon;
  final String title;
  final String why;
  final String? action;
  final Future<void> Function()? onFix;
  const _CheckItem({required this.ok, required this.icon, required this.title, required this.why, this.action, this.onFix, this.warning = false});

  @override
  Widget build(BuildContext context) {
    final c = ok ? AppColors.success : (warning ? AppColors.pending : AppColors.coral);
    return Semantics(
      label: '$title: ${ok ? 'ok' : 'pendente'}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(13)),
            child: Icon(ok ? Icons.check_rounded : icon, color: c, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.titleSmall),
              const SizedBox(height: 2),
              Text(ok ? 'Tudo certo' : why, style: context.tt.bodySmall),
            ]),
          ),
          if (!ok && onFix != null) ...[
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                backgroundColor: AppColors.coral,
                textStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w800, fontSize: 14),
              ),
              onPressed: onFix,
              child: Text(action ?? 'Resolver'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Mostra o resultado do "Testar agora" com o motivo e o ajuste que resolve.
Future<void> _showTestResult(BuildContext context, AppState app, NotifTestResult r) {
  final ok = r.shown && r.reasons.isEmpty;
  String? fixLabel;
  Future<void> Function()? fix;
  switch (r.fix) {
    case NotifFix.none:
      break;
    case NotifFix.appNotifications:
      fixLabel = 'Ligar notificações';
      fix = SystemBridge.openNotificationSettings;
    case NotifFix.channel:
      fixLabel = 'Abrir a categoria';
      fix = () => SystemBridge.openChannelSettings(app.notifications.doseChannelId(app.settings));
    case NotifFix.dnd:
      fixLabel = 'Abrir Não perturbe';
      fix = SystemBridge.openDndSettings;
    case NotifFix.battery:
      fixLabel = 'Liberar bateria';
      fix = SystemBridge.requestIgnoreBatteryOptimizations;
    case NotifFix.fullScreen:
      fixLabel = 'Permitir tela de alarme';
      fix = SystemBridge.openFullScreenIntentSettings;
    case NotifFix.appDetails:
      fixLabel = 'Abrir ajustes do app';
      fix = SystemBridge.openAppDetails;
  }
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(ok ? 'Notificação funcionando' : 'A notificação não apareceu'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.message),
          for (final reason in r.reasons) ...[
            const SizedBox(height: 8),
            Text('• $reason', style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 14),
          SelectableText(r.technical, style: c.tt.bodySmall?.copyWith(color: c.tones.ink2)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar')),
        if (fix != null)
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              fix!();
            },
            child: Text(fixLabel!),
          ),
      ],
    ),
  );
}

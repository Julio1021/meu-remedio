import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/settings.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'backup_screen.dart';
import 'privacy_screen.dart';
import 'reliability_screen.dart';
import '../widgets/time_input.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    void set(AppSettings n, {bool resched = false}) => app.updateSettings(n, reschedule: resched);

    Future<void> pick(String title, int value, List<int> options, String Function(int) label, void Function(int) onPick) async {
      final v = await showModalBottomSheet<int>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: c.tt.titleMedium),
            const SizedBox(height: 6),
            for (final o in options)
              ListTile(
                title: Text(label(o)),
                trailing: o == value ? Icon(Icons.check_rounded, color: c.cs.primary) : null,
                onTap: () => Navigator.pop(c, o),
              ),
          ]),
        ),
      );
      if (v != null) onPick(v);
    }

    String min(int m) => m == 0 ? 'Desligado' : (m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min'));

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        const SectionTitle('Aparência', padding: EdgeInsets.fromLTRB(4, 8, 4, 10)),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.light, label: Text('Claro'), icon: Icon(Icons.light_mode_rounded)),
                ButtonSegment(value: ThemeMode.dark, label: Text('Escuro'), icon: Icon(Icons.dark_mode_rounded)),
                ButtonSegment(value: ThemeMode.system, label: Text('Auto'), icon: Icon(Icons.brightness_auto_rounded)),
              ],
              selected: {s.themeMode},
              showSelectedIcon: false,
              onSelectionChanged: (v) => set(s.copyWith(themeMode: v.first)),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Text('Tamanho do texto', style: context.tt.titleSmall),
              const Spacer(),
              Text('${(s.textScale * 100).round()}%', style: context.tt.titleSmall?.copyWith(color: context.cs.primary)),
            ]),
            Row(children: [
              const Text('A', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              Expanded(
                child: Slider(
                  value: s.textScale,
                  min: 0.9,
                  max: 1.5,
                  divisions: 6,
                  label: '${(s.textScale * 100).round()}%',
                  onChanged: (v) => set(s.copyWith(textScale: v)),
                ),
              ),
              const Text('A', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
        SettingsGroup(children: [
          SwitchTile(
            icon: Icons.landscape_rounded,
            title: 'Paisagem no Início',
            subtitle: 'Céu do horário real, pássaros e o jardim das doses',
            value: s.landscape,
            onChanged: (v) => set(s.copyWith(landscape: v)),
          ),
          SwitchTile(
            icon: Icons.format_quote_rounded,
            title: 'Frases ao confirmar',
            subtitle: 'Uma frase animada a cada dose tomada (mais de 500)',
            value: s.phrases,
            onChanged: (v) => set(s.copyWith(phrases: v)),
          ),
          SwitchTile(
            icon: Icons.auto_stories_outlined,
            title: 'Reflexão do dia',
            subtitle: 'Um texto curto para ler com calma, novo a cada dia',
            value: s.dailyReflection,
            onChanged: (v) => set(s.copyWith(dailyReflection: v)),
          ),
          SwitchTile(
            icon: Icons.motion_photos_off_outlined,
            title: 'Reduzir animações',
            value: s.reduceMotion,
            onChanged: (v) => set(s.copyWith(reduceMotion: v)),
          ),
        ]),
        SettingsGroup(title: 'Lembretes', children: [
          SettingsTile(
            icon: Icons.music_note_rounded,
            title: 'Som do Meu Remédio',
            subtitle: s.customSound
                ? 'Ligado: sino de três notas. Confira com o teste de 1 minuto.'
                : 'Desligado: lembretes com o som do aparelho, como sempre',
            onTap: () => _toggleMrSound(context, app, !s.customSound),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Ouvir o som',
                onPressed: () => app.notifications.previewSound(alarm: s.alarmSound),
                icon: Icon(Icons.play_circle_outline_rounded, color: context.cs.primary),
              ),
              Switch(value: s.customSound, onChanged: (v) => _toggleMrSound(context, app, v)),
            ]),
          ),
          SettingsTile(
            icon: Icons.verified_user_rounded,
            title: 'Garantia dos lembretes',
            subtitle: 'Som de alarme, tela cheia, repetições e testes',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReliabilityScreen())),
          ),
          SettingsTile(
            icon: Icons.snooze_rounded,
            color: AppColors.pending,
            title: 'Adiar curto',
            subtitle: 'Botão "Em ${s.snoozeMinutes} min" da notificação',
            onTap: () => pick('Adiar curto', s.snoozeMinutes, const [5, 10, 15, 20, 30], min,
                (v) => set(s.copyWith(snoozeMinutes: v), resched: true)),
          ),
          SettingsTile(
            icon: Icons.more_time_rounded,
            color: AppColors.pending,
            title: 'Adiar longo',
            subtitle: 'Botão "Adiar ${s.postponeMinutes} min" da notificação',
            onTap: () => pick('Adiar longo', s.postponeMinutes, const [15, 30, 45, 60, 90, 120], min,
                (v) => set(s.copyWith(postponeMinutes: v), resched: true)),
          ),
          SettingsTile(
            icon: Icons.notifications_paused_outlined,
            color: AppColors.info,
            title: 'Aviso antecipado',
            subtitle: s.advanceMinutes == 0 ? 'Desligado' : '${min(s.advanceMinutes)} antes de cada dose',
            onTap: () => pick('Avisar antes da dose', s.advanceMinutes, const [0, 5, 10, 15, 30], min,
                (v) => set(s.copyWith(advanceMinutes: v), resched: true)),
          ),
          SwitchTile(
            icon: Icons.wb_sunny_outlined,
            color: AppColors.info,
            title: 'Resumo diário',
            subtitle: s.dailySummary ? 'Todos os dias às ${s.dailySummaryTime}' : 'Desligado',
            value: s.dailySummary,
            onChanged: (v) async {
              if (v) {
                final (h, m) = parseHm(s.dailySummaryTime);
                final t = await askTime(context, initial: TimeOfDay(hour: h, minute: m), title: 'Horário do resumo');
                set(s.copyWith(dailySummary: true, dailySummaryTime: t == null ? null : hm(t.hour, t.minute)), resched: true);
              } else {
                set(s.copyWith(dailySummary: false), resched: true);
              }
            },
          ),
        ]),
        SettingsGroup(title: 'Situação das doses', children: [
          SettingsTile(
            icon: Icons.error_outline_rounded,
            color: AppColors.pending,
            title: 'Marcar como atrasada após',
            subtitle: min(s.lateAfterMinutes),
            onTap: () => pick('Atrasada após', s.lateAfterMinutes, const [5, 10, 15, 30, 60], min, (v) => set(s.copyWith(lateAfterMinutes: v))),
          ),
          SettingsTile(
            icon: Icons.help_outline_rounded,
            color: AppColors.danger,
            title: 'Marcar "sem registro" após',
            subtitle: min(s.missedAfterMinutes),
            onTap: () => pick('Sem registro após', s.missedAfterMinutes, const [60, 120, 240, 480, 720], min,
                (v) => set(s.copyWith(missedAfterMinutes: v))),
          ),
        ]),
        SettingsGroup(title: 'Dados', children: [
          SettingsTile(
            icon: Icons.shield_outlined,
            title: 'Privacidade',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen())),
          ),
          SettingsTile(
            icon: Icons.backup_outlined,
            title: 'Backup e restauração',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen())),
          ),
          if (!s.demoData)
            SettingsTile(
              icon: Icons.science_outlined,
              color: const Color(0xFF7C5CD6),
              title: 'Ver com dados de exemplo',
              subtitle: 'Cria um perfil "Demonstração" separado',
              onTap: () async {
                await app.loadDemo();
                if (context.mounted) showSnack(context, 'Perfil de demonstração criado e ativado.');
              },
            )
          else
            SettingsTile(
              icon: Icons.cleaning_services_outlined,
              color: const Color(0xFF7C5CD6),
              title: 'Remover dados de exemplo',
              onTap: () async {
                await app.removeDemo();
                if (context.mounted) showSnack(context, 'Dados de demonstração removidos.');
              },
            ),
        ]),
      ]),
    );
  }
}

/// Liga ou desliga o som do Meu Remédio. Ao ligar, o Android cria categorias
/// novas de notificação; por isso já agenda um lembrete de teste para a
/// pessoa conferir que ele aparece na tela e toca.
Future<void> _toggleMrSound(BuildContext context, AppState app, bool on) async {
  if (on) {
    final ok = await confirmDialog(context,
        title: 'Usar o som do Meu Remédio?',
        message: 'O Android trata o som novo como uma categoria nova de lembrete, sem os ajustes que o seu celular '
            'já tem para os lembretes atuais. Vou mandar um lembrete de teste em 1 minuto: se ele não aparecer na tela '
            'ou não tocar, volte aqui e desligue o som novo.',
        confirm: 'Ligar e testar');
    if (!ok) return;
  }
  await app.updateSettings(app.settings.copyWith(customSound: on), reschedule: true);
  if (!on) return;
  final at = await app.notifications.scheduleTest(app.settings, minutes: 1);
  await app.checkReliability();
  if (context.mounted) showSnack(context, 'Lembrete de teste às ${fmtTime(at)}. Pode fechar o app.');
}

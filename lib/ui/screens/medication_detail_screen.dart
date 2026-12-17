import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/analytics.dart';
import '../../domain/schedule_engine.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'medication_form_screen.dart';
import 'stock_detail_screen.dart';

class MedicationDetailScreen extends StatefulWidget {
  final int medId;
  const MedicationDetailScreen({super.key, required this.medId});

  @override
  State<MedicationDetailScreen> createState() => _MedicationDetailScreenState();
}

class _MedicationDetailScreenState extends State<MedicationDetailScreen> {
  List<DoseRecord> _records = [];
  List<ChangeLogEntry> _log = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = context.read<AppState>().db;
    final r = await db.recordsForMed(widget.medId, limit: 30);
    final l = await db.changeLog(widget.medId);
    if (mounted) {
      setState(() {
        _records = r;
        _log = l;
      });
    }
  }

  Future<void> _setStatus(MedStatus st) async {
    final app = context.read<AppState>();
    const msgs = {
      MedStatus.paused: ('Pausar tratamento?', 'Os lembretes serão suspensos até você retomar. O histórico é preservado.', 'Pausar'),
      MedStatus.ended: ('Encerrar tratamento?', 'Os lembretes futuros serão removidos. O histórico é preservado.', 'Encerrar'),
      MedStatus.active: ('Retomar tratamento?', 'Os lembretes voltarão a partir de agora.', 'Retomar'),
    };
    final (t, m, c) = msgs[st]!;
    if (!await confirmDialog(context, title: t, message: m, confirm: c)) return;
    await app.setMedStatus(widget.medId, st);
    await _load();
    if (mounted) showSnack(context, st == MedStatus.active ? 'Tratamento retomado.' : (st == MedStatus.paused ? 'Tratamento pausado.' : 'Tratamento encerrado.'));
  }

  Future<void> _delete(Medication m) async {
    final ok = await confirmDialog(
      context,
      title: 'Excluir ${m.displayName}?',
      message: 'Isto apaga o medicamento, seu histórico de doses e de estoque. Esta ação não pode ser desfeita. '
          'Se quiser apenas parar, prefira "Encerrar tratamento".',
      confirm: 'Excluir',
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<AppState>().deleteMedication(m.id!);
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text('${m.displayName} excluído.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final m = app.medById(widget.medId);
    if (m == null) return const Scaffold(body: Center(child: Text('Remédio não encontrado.')));
    final t = context.tones;
    final s = app.currentSchedule(m.id!);
    final allSched = app.schedules[m.id] ?? const <Schedule>[];
    final active = allSched.where((x) => x.effectiveTo == null).toList();
    final perDay = active.isEmpty ? 0.0 : ScheduleEngine.averageDosesPerDay(active, DateTime.now());
    final est = StockEstimate.compute(stockQty: m.stockQty, doseQty: m.doseQty, dosesPerDay: perDay, now: DateTime.now());
    final color = Color(m.color);
    final statusText = switch (m.status) {
      MedStatus.active => m.isPrn ? 'Uso eventual' : 'Em uso',
      MedStatus.paused => 'Pausado',
      MedStatus.ended => 'Encerrado',
    };
    final times = s == null || s.kind != ScheduleKind.fixed ? const <String>[] : ([...s.times]..sort());
    final recent = _records.take(14).toList();
    final takenCount = recent.where((r) => r.status == RecordStatus.taken).length;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: m.favorite ? 'Remover dos favoritos' : 'Favoritar',
            onPressed: () => app.toggleFavorite(m),
            icon: Icon(m.favorite ? Icons.star_rounded : Icons.star_outline_rounded, color: m.favorite ? AppColors.pending : null),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) {
              if (v == 'pause') _setStatus(MedStatus.paused);
              if (v == 'resume') _setStatus(MedStatus.active);
              if (v == 'end') _setStatus(MedStatus.ended);
              if (v == 'delete') _delete(m);
            },
            itemBuilder: (_) => [
              if (m.status == MedStatus.active && !m.isPrn) const PopupMenuItem(value: 'pause', child: Text('Pausar tratamento')),
              if (m.status != MedStatus.active) const PopupMenuItem(value: 'resume', child: Text('Retomar tratamento')),
              if (m.status != MedStatus.ended) const PopupMenuItem(value: 'end', child: Text('Encerrar tratamento')),
              const PopupMenuItem(value: 'delete', child: Text('Excluir')),
            ],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        Center(child: MedAvatar(m, size: 92)),
        const SizedBox(height: 14),
        Text(m.displayName, textAlign: TextAlign.center, style: context.tt.headlineMedium),
        const SizedBox(height: 4),
        Text(
          [m.form, m.doseDescription, if ((m.activeIngredient ?? '').isNotEmpty) m.activeIngredient!].join(' • '),
          textAlign: TextAlign.center,
          style: context.tt.bodyMedium?.copyWith(color: t.ink2),
        ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: (m.status == MedStatus.active ? color : AppColors.neutral).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(statusText,
                style: TextStyle(color: m.status == MedStatus.active ? color : AppColors.neutral, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: _QuickAction(
              icon: Icons.edit_rounded,
              label: 'Editar',
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => MedicationFormScreen(editing: m)));
                _load();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: m.status == MedStatus.active
                ? _QuickAction(
                    icon: m.isPrn ? Icons.stop_circle_outlined : Icons.pause_circle_outline_rounded,
                    label: m.isPrn ? 'Encerrar' : 'Pausar',
                    onTap: () => _setStatus(m.isPrn ? MedStatus.ended : MedStatus.paused),
                  )
                : _QuickAction(icon: Icons.play_circle_outline_rounded, label: 'Retomar', onTap: () => _setStatus(MedStatus.active)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _QuickAction(
              icon: Icons.inventory_2_outlined,
              label: 'Estoque',
              onTap: () => m.stockEnabled
                  ? Navigator.push(context, MaterialPageRoute(builder: (_) => StockDetailScreen(medId: m.id!)))
                  : Navigator.push(context, MaterialPageRoute(builder: (_) => MedicationFormScreen(editing: m, initialStep: 2))),
            ),
          ),
        ]),
        if (!m.isPrn) ...[
          const SectionTitle('Horários'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (times.isNotEmpty)
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final x in times)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(14)),
                      child: Text(x,
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800, color: color, fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                ]),
              if (times.isNotEmpty) const SizedBox(height: 12),
              Text(s == null ? 'Sem horários vigentes.' : ScheduleEngine.describe(s), style: context.tt.bodyMedium),
              if (s != null) ...[
                const SizedBox(height: 4),
                Text(
                  s.endDate == null
                      ? 'Desde ${fmtDate(parseDateKey(s.startDate))} • uso contínuo'
                      : '${fmtDate(parseDateKey(s.startDate))} a ${fmtDate(parseDateKey(s.endDate!))}',
                  style: context.tt.bodySmall,
                ),
              ],
            ]),
          ),
        ] else ...[
          const SectionTitle('Limites informados'),
          Panel(
            child: Column(children: [
              LabeledValue('Intervalo mínimo', (m.prnMinIntervalHours ?? 0) > 0 ? '${fmtQty(m.prnMinIntervalHours!)} h' : 'Não informado'),
              LabeledValue('Máximo em 24 h', (m.prnMaxPerDay ?? 0) > 0 ? '${m.prnMaxPerDay} uso(s)' : 'Não informado'),
            ]),
          ),
        ],
        if ((m.instructions ?? '').isNotEmpty || (m.foodNote ?? '').isNotEmpty || (m.notes ?? '').isNotEmpty) ...[
          const SectionTitle('Como tomar'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((m.instructions ?? '').isNotEmpty) _Note(Icons.medical_information_outlined, 'Orientação', m.instructions!),
              if ((m.foodNote ?? '').isNotEmpty) _Note(Icons.restaurant_rounded, 'Alimentação', m.foodNote!),
              if ((m.notes ?? '').isNotEmpty) _Note(Icons.sticky_note_2_outlined, 'Anotações', m.notes!),
            ]),
          ),
        ],
        if (m.stockEnabled) ...[
          const SectionTitle('Estoque'),
          Panel(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StockDetailScreen(medId: m.id!))),
            child: Row(children: [
              ProgressRing(
                value: m.stockMin <= 0 ? 1 : (m.stockQty / (m.stockMin * 4)).clamp(0, 1).toDouble(),
                size: 56,
                stroke: 6,
                color: m.stockQty <= m.stockMin ? AppColors.danger : AppColors.info,
                track: t.surface2,
                child: Icon(Icons.inventory_2_rounded, size: 22, color: m.stockQty <= m.stockMin ? AppColors.danger : AppColors.info),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${fmtQty(m.stockQty)} ${m.stockUnit}', style: context.tt.titleMedium),
                  Text(
                    est.daysLeft == null
                        ? 'Sem consumo programado'
                        : 'Dura cerca de ${est.daysLeft!.floor()} dia(s) • até ${fmtDate(est.runOutDate!)}',
                    style: context.tt.bodySmall,
                  ),
                  if (m.expiryDate != null) Text('Validade: ${fmtDate(parseDateKey(m.expiryDate!))}', style: context.tt.bodySmall),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: t.ink3),
            ]),
          ),
        ],
        const SectionTitle('Últimos registros'),
        if (recent.isEmpty)
          Panel(child: Text('Ainda não há registros deste remédio.', style: context.tt.bodyMedium?.copyWith(color: t.ink2)))
        else
          Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(children: [
                  Expanded(child: Text('$takenCount de ${recent.length} registros recentes como tomado', style: context.tt.bodySmall)),
                ]),
              ),
              for (final r in recent.take(8))
                ListTile(
                  dense: true,
                  leading: Icon(_iconFor(r.status), color: _colorFor(r.status)),
                  title: Text('${fmtWeekdayShort(parseDtKey(r.scheduledAt))} ${fmtDate(parseDtKey(r.scheduledAt)).substring(0, 5)} • ${fmtTime(parseDtKey(r.scheduledAt))}'),
                  subtitle: Text('${_labelFor(r.status)} às ${fmtTime(parseDtKey(r.actionAt))}'),
                ),
            ]),
          ),
        if (_log.isNotEmpty) ...[
          const SectionTitle('Alterações no tratamento'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final l in _log.take(10))
                ListTile(
                  dense: true,
                  leading: Icon(Icons.history_rounded, color: t.ink3),
                  title: Text(l.description),
                  subtitle: Text(fmtDateTime(parseDtKey(l.createdAt))),
                ),
              if (allSched.length > 1)
                ExpansionTile(
                  shape: const Border(),
                  title: Text('Regras de horário anteriores', style: context.tt.titleSmall),
                  children: [
                    for (final x in allSched.reversed.where((x) => x.effectiveTo != null))
                      ListTile(
                        dense: true,
                        title: Text(ScheduleEngine.describe(x)),
                        subtitle: Text('De ${fmtDateTime(parseDtKey(x.effectiveFrom))} até ${fmtDateTime(parseDtKey(x.effectiveTo!))}'),
                      ),
                  ],
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  static IconData _iconFor(RecordStatus s) => switch (s) {
        RecordStatus.taken => Icons.check_circle_rounded,
        RecordStatus.skipped => Icons.do_not_disturb_on_outlined,
        RecordStatus.snoozed => Icons.snooze_rounded,
        RecordStatus.cancelled => Icons.block_rounded,
      };
  static Color _colorFor(RecordStatus s) => switch (s) {
        RecordStatus.taken => AppColors.success,
        RecordStatus.skipped => AppColors.danger,
        RecordStatus.snoozed => AppColors.pending,
        RecordStatus.cancelled => AppColors.neutral,
      };
  static String _labelFor(RecordStatus s) => switch (s) {
        RecordStatus.taken => 'Tomado',
        RecordStatus.skipped => 'Não tomado',
        RecordStatus.snoozed => 'Adiado',
        RecordStatus.cancelled => 'Cancelado',
      };
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        onTap: onTap,
        child: Column(children: [
          Icon(icon, color: context.cs.primary, size: 26),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelMedium),
        ]),
      );
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Note(this.icon, this.title, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: context.cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.labelMedium?.copyWith(color: context.tones.ink2)),
              const SizedBox(height: 2),
              Text(text, style: context.tt.bodyMedium),
            ]),
          ),
        ]),
      );
}

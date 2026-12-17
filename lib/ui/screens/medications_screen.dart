import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/analytics.dart';
import '../../domain/schedule_engine.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'medication_detail_screen.dart';
import 'medication_form_screen.dart';

enum _Filter { active, prn, paused, ended }

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key});

  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  String _q = '';
  _Filter _filter = _Filter.active;

  static const _labels = {
    _Filter.active: 'Em uso',
    _Filter.prn: 'Eventuais',
    _Filter.paused: 'Pausados',
    _Filter.ended: 'Encerrados',
  };

  bool _inFilter(Medication m, _Filter f) => switch (f) {
        _Filter.active => m.status == MedStatus.active && !m.isPrn,
        _Filter.prn => m.isPrn && m.status != MedStatus.ended,
        _Filter.paused => m.status == MedStatus.paused && !m.isPrn,
        _Filter.ended => m.status == MedStatus.ended,
      };

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final q = _q.toLowerCase();
    final list = app.meds
        .where((m) => _inFilter(m, _filter))
        .where((m) => q.isEmpty || m.name.toLowerCase().contains(q) || (m.activeIngredient ?? '').toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final counts = {for (final f in _Filter.values) f: app.meds.where((m) => _inFilter(m, f)).length};

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-med',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicationFormScreen())),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Adicionar'),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.only(bottom: 110), children: [
          PageTitle('Remédios', overline: '${counts[_Filter.active]! + counts[_Filter.prn]!} em uso'),
          if (app.meds.length > 4)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: TextField(
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Buscar remédio'),
              ),
            ),
          SizedBox(
            height: 58,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              children: [
                for (final f in _Filter.values)
                  if (f == _Filter.active || counts[f]! > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${_labels[f]}  ${counts[f]}'),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
              ],
            ),
          ),
          if (list.isEmpty)
            EmptyState(
              icon: Icons.medication_outlined,
              title: app.meds.isEmpty ? 'Nenhum remédio ainda' : 'Nada por aqui',
              message: app.meds.isEmpty
                  ? 'Toque em "Adicionar" para cadastrar o primeiro remédio e seus horários.'
                  : (q.isEmpty ? 'Nenhum remédio nesta categoria.' : 'Nenhum resultado para "$_q".'),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Column(children: [
                for (final m in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: MedCard(m)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Cartão de um remédio na lista.
class MedCard extends StatelessWidget {
  final Medication m;
  const MedCard(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final s = app.currentSchedule(m.id!);
    final t = context.tones;
    final active = m.status == MedStatus.active;
    final times = s == null ? const <String>[] : (s.kind == ScheduleKind.fixed ? ([...s.times]..sort()) : const <String>[]);
    String freq;
    if (m.isPrn) {
      freq = 'Quando necessário';
    } else if (s == null) {
      freq = 'Sem horários';
    } else if (s.kind == ScheduleKind.interval) {
      freq = 'A cada ${fmtQty(s.intervalHours)} h, desde ${s.intervalStart}';
    } else {
      freq = switch (s.daysMode) {
        DaysMode.daily => times.length == 1 ? 'Todo dia' : '${times.length}x ao dia',
        DaysMode.weekdays => s.weekdays.length == 7 ? 'Todo dia' : s.weekdays.map((w) => weekdayNames[w - 1].substring(0, 3)).join(', '),
        DaysMode.everyN => s.everyN == 2 ? 'Dias alternados' : 'A cada ${s.everyN} dias',
      };
    }
    double? days;
    if (m.stockEnabled && active && s != null && !m.isPrn) {
      final perDay = ScheduleEngine.averageDosesPerDay([s], DateTime.now());
      days = StockEstimate.compute(stockQty: m.stockQty, doseQty: m.doseQty, dosesPerDay: perDay, now: DateTime.now()).daysLeft;
    }
    final low = m.stockEnabled && m.stockQty <= m.stockMin;

    return Panel(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedicationDetailScreen(medId: m.id!))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MedAvatar(m, size: 54, muted: !active),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(m.displayName,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleMedium?.copyWith(color: active ? null : t.ink2)),
              ),
              if (m.favorite) const Icon(Icons.star_rounded, size: 20, color: AppColors.pending),
            ]),
            const SizedBox(height: 2),
            Text('${m.doseDescription} • $freq', style: context.tt.bodySmall),
            if (times.isNotEmpty || !active || m.stockEnabled) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (!active) _Tag(m.status == MedStatus.paused ? 'Pausado' : 'Encerrado', AppColors.neutral),
                if (active) for (final x in times.take(4)) TimeChip(x, color: Color(m.color)),
                if (active && times.length > 4) TimeChip('+${times.length - 4}', color: Color(m.color)),
                if (m.stockEnabled)
                  _Tag(
                    days == null
                        ? '${fmtQty(m.stockQty)} ${_short(m.stockUnit)}'
                        : '${fmtQty(m.stockQty)} ${_short(m.stockUnit)} • ~${days.floor()} dias',
                    low ? AppColors.danger : AppColors.info,
                    icon: Icons.inventory_2_rounded,
                  ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  static String _short(String unit) => unit.replaceAll(RegExp(r'\(.*\)'), '').trim();
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const _Tag(this.text, this.color, {this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: context.isDark ? 0.22 : 0.11), borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w800)),
        ]),
      );
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/analytics.dart';
import '../../domain/schedule_engine.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

/// Visão geral do estoque de todos os medicamentos do perfil.
class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final list = app.meds.where((m) => m.stockEnabled && m.status != MedStatus.ended).toList();
    final without = app.meds.where((m) => !m.stockEnabled && m.status != MedStatus.ended).toList();
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Controle de estoque')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Nenhum estoque controlado',
            message: 'Ative o controle de estoque na edição de um medicamento para acompanhar quanto resta.',
          ),
        for (final m in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Builder(builder: (context) {
              final active = (app.schedules[m.id] ?? const <Schedule>[]).where((s) => s.effectiveTo == null).toList();
              final perDay = m.status == MedStatus.active && active.isNotEmpty ? ScheduleEngine.averageDosesPerDay(active, now) : 0.0;
              final est = StockEstimate.compute(stockQty: m.stockQty, doseQty: m.doseQty, dosesPerDay: perDay, now: now);
              final empty = m.stockQty <= 0;
              final low = !empty && m.stockQty <= m.stockMin;
              final color = empty ? AppColors.danger : (low ? AppColors.pending : AppColors.success);
              final expSoon = m.expiryDate != null && parseDateKey(m.expiryDate!).difference(now).inDays <= 30;
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StockDetailScreen(medId: m.id!))),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      MedAvatar(m),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            est.daysLeft == null ? 'Sem consumo programado' : 'Estimativa: ~${_days(est.daysLeft!)}',
                            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                          ),
                          if (expSoon)
                            Text('Validade: ${fmtDate(parseDateKey(m.expiryDate!))}',
                                style: const TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(fmtQty(m.stockQty), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
                        Text(empty ? 'Esgotado' : (low ? 'Baixo' : m.stockUnit),
                            style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                      ]),
                    ]),
                  ),
                ),
              );
            }),
          ),
        if (without.isNotEmpty) ...[
          const SectionTitle('Sem controle de estoque'),
          Text(without.map((m) => m.displayName).join(', '), style: TextStyle(color: cs.onSurfaceVariant)),
        ],
        const SizedBox(height: 16),
        Text('As estimativas consideram a programação atual e as doses confirmadas. Doses não confirmadas não são descontadas.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

class StockDetailScreen extends StatefulWidget {
  final int medId;
  const StockDetailScreen({super.key, required this.medId});

  @override
  State<StockDetailScreen> createState() => _StockDetailScreenState();
}

class _StockDetailScreenState extends State<StockDetailScreen> {
  List<StockMovement> _moves = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await context.read<AppState>().db.movements(widget.medId);
    if (mounted) setState(() => _moves = m);
  }

  Future<void> _movement(Medication m, StockMoveType type) async {
    final qty = TextEditingController();
    final note = TextEditingController();
    final title = switch (type) {
      StockMoveType.purchase => 'Registrar compra / entrada',
      StockMoveType.loss => 'Registrar perda ou descarte',
      _ => 'Ajuste manual (saldo atual)',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: qty,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: type == StockMoveType.adjust ? 'Novo saldo' : 'Quantidade',
              suffixText: m.stockUnit,
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    final v = parseQty(qty.text);
    final n = note.text.trim().isEmpty ? null : note.text.trim();
    if (ok != true || !mounted) return;
    if (v == null || v < 0) {
      showSnack(context, 'Quantidade inválida.');
      return;
    }
    final app = context.read<AppState>();
    if (type == StockMoveType.adjust) {
      await app.stockSet(m.id!, v, note: n);
    } else {
      await app.stockMove(m.id!, type, type == StockMoveType.loss ? -v : v, note: n);
    }
    await _load();
    if (mounted) showSnack(context, 'Estoque atualizado.');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final m = app.medById(widget.medId);
    if (m == null) return const Scaffold(body: Center(child: Text('Medicamento não encontrado.')));
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final active = (app.schedules[m.id] ?? const <Schedule>[]).where((s) => s.effectiveTo == null).toList();
    final perDay = m.status == MedStatus.active && active.isNotEmpty ? ScheduleEngine.averageDosesPerDay(active, now) : 0.0;
    final est = StockEstimate.compute(stockQty: m.stockQty, doseQty: m.doseQty, dosesPerDay: perDay, now: now);

    return Scaffold(
      appBar: AppBar(title: Text(m.displayName)),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            MedAvatar(m, size: 52),
            const SizedBox(height: 10),
            Text(fmtQty(m.stockQty), style: context.tt.displaySmall),
            Text(unitFor(m.stockQty, m.stockUnit), style: context.tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            Text(
              est.daysLeft == null
                  ? 'Sem consumo programado no momento.'
                  : 'Dura cerca de ${_days(est.daysLeft!)}, até ${fmtDate(est.runOutDate!)}',
              textAlign: TextAlign.center,
              style: context.tt.titleSmall,
            ),
            const SizedBox(height: 4),
            Text('Estimativa pela programação atual: ${qtyUnit(perDay * m.doseQty, m.stockUnit)} por dia.',
                textAlign: TextAlign.center, style: context.tt.bodySmall),
            if (m.stockMin > 0)
              Text('Avisa quando restar ${qtyUnit(m.stockMin, m.stockUnit)}.', textAlign: TextAlign.center, style: context.tt.bodySmall),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _MoveButton(icon: Icons.add_shopping_cart_rounded, label: 'Comprei', color: AppColors.success, onTap: () => _movement(m, StockMoveType.purchase))),
          const SizedBox(width: 10),
          Expanded(child: _MoveButton(icon: Icons.tune_rounded, label: 'Ajustar', color: AppColors.info, onTap: () => _movement(m, StockMoveType.adjust))),
          const SizedBox(width: 10),
          Expanded(child: _MoveButton(icon: Icons.delete_sweep_outlined, label: 'Perda', color: AppColors.danger, onTap: () => _movement(m, StockMoveType.loss))),
        ]),
        const SectionTitle('Movimentações'),
        if (_moves.isEmpty)
          Text('Nenhuma movimentação.', style: TextStyle(color: cs.onSurfaceVariant))
        else
          Card(
            child: Column(children: [
              for (final mv in _moves)
                ListTile(
                  dense: true,
                  leading: Icon(mv.qty >= 0 ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      color: mv.qty >= 0 ? AppColors.success : AppColors.pending),
                  title: Text('${stockMoveLabels[mv.type]} • ${mv.qty >= 0 ? '+' : ''}${fmtQty(mv.qty)}'),
                  subtitle: Text('${fmtDateTime(parseDtKey(mv.createdAt))}${mv.note == null ? '' : ' • ${mv.note}'}'),
                  trailing: Text('Saldo ${fmtQty(mv.balance)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
      ]),
    );
  }
}

class _MoveButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _MoveButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        onTap: onTap,
        child: Column(children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelMedium),
        ]),
      );
}

String _days(double d) => d.floor() == 1 ? '1 dia' : '${d.floor()} dias';

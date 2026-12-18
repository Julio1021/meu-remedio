import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/schedule_engine.dart';
import '../../services/dose_service.dart';
import '../../state/app_state.dart';
import 'celebration.dart';
import 'time_input.dart';

// ============================================================== estrutura

/// Bloco branco com cantos generosos — a unidade visual do app.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    if (!context.isDark) {
      // Tema claro: vidro branco com brilho, borda branca e sombra suave.
      return DecoratedBox(
        decoration: glassDecoration(radius: radius + 4, tint: color, border: borderColor),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius + 4)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      );
    }
    return Material(
      color: color ?? context.cs.surface,
      shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: borderColor ?? context.tones.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Título de seção: rótulo pequeno em caixa-alta + ação opcional.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 24, 4, 10)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text.toUpperCase(), style: context.tt.labelSmall),
            ),
          ),
          if (trailing != null) DefaultTextStyle.merge(style: context.tt.labelMedium?.copyWith(color: context.tones.ink2), child: trailing!),
        ]),
      );
}

/// Título grande das telas principais (sem barra de app).
class PageTitle extends StatelessWidget {
  final String title;
  final String? overline;
  final List<Widget> actions;
  const PageTitle(this.title, {super.key, this.overline, this.actions = const []});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (overline != null) Text(overline!.toUpperCase(), style: context.tt.labelSmall),
              if (overline != null) const SizedBox(height: 4),
              Semantics(header: true, child: Text(title, style: context.tt.headlineMedium)),
            ]),
          ),
          ...actions,
        ]),
      );
}

/// Botão redondo suave usado nos cabeçalhos.
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool dot;
  final Color? dotColor;
  const RoundIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.dot = false, this.dotColor});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: Material(
            color: context.isDark ? context.cs.surface : Colors.white,
            shape: CircleBorder(side: BorderSide(color: context.isDark ? context.tones.line : Colors.white)),
            elevation: context.isDark ? 0 : 3,
            shadowColor: const Color(0x33141A0A),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: context.isDark ? 46 : 50,
                height: context.isDark ? 46 : 50,
                child: Stack(alignment: Alignment.center, children: [
                  Icon(icon, size: 22, color: context.cs.onSurface),
                  if (dot)
                    Positioned(
                      top: 11,
                      right: 11,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: dotColor ?? AppColors.coral,
                          shape: BoxShape.circle,
                          border: Border.all(color: context.cs.surface, width: 2),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: context.tones.primarySoft, borderRadius: BorderRadius.circular(28)),
            child: Icon(icon, size: 40, color: context.cs.primary),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: context.tt.titleLarge),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: context.tt.bodyMedium?.copyWith(color: context.tones.ink2)),
          if (action != null) ...[const SizedBox(height: 22), action!],
        ]),
      );
}

/// Situação da dose: sempre ícone + texto, nunca só cor.
class StatusChip extends StatelessWidget {
  final DoseStatus status;
  final String? suffix;
  const StatusChip(this.status, {super.key, this.suffix});

  @override
  Widget build(BuildContext context) {
    // Tema claro: a próxima dose ganha selo em limão fluorescente com texto preto.
    final neon = status == DoseStatus.next && !context.isDark;
    final c = neon ? AppColors.ink : AppColors.forStatus(status);
    final label = doseStatusLabels[status]! + (suffix == null ? '' : ' $suffix');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: neon ? AppColors.limeNeon : c.withValues(alpha: context.isDark ? 0.22 : 0.12), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(AppColors.iconForStatus(status), size: 14, color: c),
        const SizedBox(width: 5),
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

/// Ícone do remédio: quadrado arredondado na cor escolhida (ou a foto).
class MedAvatar extends StatelessWidget {
  final Medication med;
  final double size;
  final bool muted;
  const MedAvatar(this.med, {super.key, this.size = 46, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final c = Color(med.color);
    final photo = med.photoPath;
    final r = BorderRadius.circular(size * 0.32);
    if (photo != null && File(photo).existsSync()) {
      return ClipRRect(
        borderRadius: r,
        child: Opacity(
          opacity: muted ? 0.55 : 1,
          child: Image.file(File(photo), width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round(), semanticLabel: 'Foto de ${med.name}'),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: muted ? context.tones.surface2 : c.withValues(alpha: context.isDark ? 0.25 : 0.13),
        borderRadius: r,
      ),
      child: Icon(iconForForm(med.form), color: muted ? context.tones.ink3 : c, size: size * 0.52, semanticLabel: med.form),
    );
  }
}

/// Anel de progresso (doses tomadas / programadas).
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;
  const ProgressRing({super.key, required this.value, this.size = 64, this.stroke = 7, required this.color, required this.track, this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value.clamp(0, 1).toDouble(), stroke, color, track),
          child: Center(child: child),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double v;
  final double stroke;
  final Color color;
  final Color track;
  _RingPainter(this.v, this.stroke, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track || o.stroke != stroke;
}

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  const StatCard({super.key, required this.label, required this.value, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(height: 12),
          Text(value, style: context.tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: context.tt.bodySmall?.copyWith(height: 1.25)),
        ]),
      );
}

/// Grade de indicadores em duas colunas que acompanha a altura do conteúdo.
class StatGrid extends StatelessWidget {
  final List<Widget> children;
  const StatGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
            ]),
          ),
        ],
      ]);
}

class LabeledValue extends StatelessWidget {
  final String label;
  final String value;
  const LabeledValue(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(label, style: context.tt.bodyMedium?.copyWith(color: context.tones.ink2))),
          const SizedBox(width: 10),
          Expanded(flex: 3, child: Text(value, style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Grupo de opções em lista (estilo ajustes do sistema).
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  const SettingsGroup({super.key, this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(Divider(indent: 64, height: 1, color: context.tones.line));
      items.add(children[i]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null) SectionTitle(title!),
      Panel(padding: EdgeInsets.zero, child: Column(children: items)),
    ]);
  }
}

/// Linha de opção com ícone em quadrado colorido.
class SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const SettingsTile({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: color == null && !context.isDark ? AppColors.limeSoft : c.withValues(alpha: context.isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(context.isDark ? 12 : 14)),
            child: Icon(icon, color: c, size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.titleSmall),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: context.tt.bodySmall),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          trailing ?? (onTap != null ? Icon(Icons.chevron_right_rounded, color: context.tones.ink3) : const SizedBox()),
        ]),
      ),
    );
  }
}

/// Opção liga/desliga no padrão de [SettingsTile].
class SwitchTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const SwitchTile({super.key, required this.icon, required this.title, this.subtitle, required this.value, required this.onChanged, this.color});

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: SettingsTile(
          icon: icon,
          color: color,
          title: title,
          subtitle: subtitle,
          onTap: () => onChanged(!value),
          trailing: Switch(value: value, onChanged: onChanged),
        ),
      );
}

/// Chip de horário (ex.: 08:00).
class TimeChip extends StatelessWidget {
  final String text;
  final Color? color;
  const TimeChip(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    final limeChip = color == null && !context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: limeChip ? AppColors.limeSoft : c.withValues(alpha: context.isDark ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(context.isDark ? 9 : 20)),
      child: Text(text, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: c, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

// =============================================================== diálogos

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirm = 'Confirmar', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? AppColors.danger : null,
            minimumSize: const Size(110, 48),
          ),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}

void showSnack(BuildContext context, String msg, {VoidCallback? onUndo}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    duration: const Duration(seconds: 4),
    action: onUndo == null ? null : SnackBarAction(label: 'DESFAZER', onPressed: onUndo),
  ));
}

/// Horário [hour]:[minute] mais próximo de [ref] (no dia anterior, no mesmo
/// dia ou no seguinte) que já tenha passado. Assim, uma dose das 23:00
/// tomada à 00:30 fica no dia certo. Nulo se o horário ainda não chegou.
DateTime? pastTimeNear(DateTime ref, int hour, int minute, {DateTime? now}) {
  final limit = (now ?? DateTime.now()).add(const Duration(minutes: 1));
  final options = [
    for (final k in const [-1, 0, 1]) DateTime(ref.year, ref.month, ref.day + k, hour, minute),
  ].where((x) => !x.isAfter(limit)).toList()
    ..sort((a, b) => a.difference(ref).abs().compareTo(b.difference(ref).abs()));
  return options.isEmpty ? null : options.first;
}

/// Comemora uma confirmação: frase animada (ou aviso simples, se as frases
/// estiverem desligadas), sempre com opção de desfazer.
Future<void> celebrateDose(
  NavigatorState nav,
  ScaffoldMessengerState messenger,
  AppState app, {
  required String detail,
  VoidCallback? onUndo,
  String headline = 'Dose registrada',
}) async {
  if (!app.settings.phrases) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('$headline: $detail'),
      action: onUndo == null ? null : SnackBarAction(label: 'DESFAZER', onPressed: onUndo),
    ));
    return;
  }
  final phrase = await app.nextPhrase();
  final reflection = await app.reflectionToOffer();
  await showCelebration(nav,
      phrase: phrase,
      headline: headline,
      detail: detail,
      onUndo: onUndo,
      reduceMotion: app.settings.reduceMotion,
      reflection: reflection,
      onReflectionOpened: app.markReflectionRead);
}

/// Registra a dose como tomada e comemora com uma frase.
Future<void> quickTake(BuildContext context, DoseView d, {DateTime? at}) async {
  final app = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  HapticFeedback.mediumImpact();
  final res = await app.takeDose(d.med.id!, d.scheduledAt, at: at);
  if (res == ConfirmResult.alreadyTaken) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(const SnackBar(content: Text('Esta dose já estava registrada.')));
    return;
  }
  await celebrateDose(nav, messenger, app,
      detail: '${d.med.displayName} • ${fmtTime(at ?? DateTime.now())}', onUndo: () => app.undoDose(d.med.id!, d.scheduledAt));
}

// ================================================================ doses

/// Linha de uma dose na agenda: horário, remédio, situação e botão de tomar.
class DoseTile extends StatelessWidget {
  final DoseView dose;
  final bool showDate;
  const DoseTile(this.dose, {super.key, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final d = dose;
    final t = context.tones;
    final done = d.status == DoseStatus.taken;
    final closed = done || d.status == DoseStatus.cancelled || d.status == DoseStatus.skipped;
    final name = d.record?.medName ?? d.med.displayName;
    final statusColor = d.status == DoseStatus.next && !context.isDark ? AppColors.limeInk : AppColors.forStatus(d.status);
    final emphasize = d.status == DoseStatus.late || d.status == DoseStatus.missed || d.status == DoseStatus.next;
    String? detail;
    if (done && d.record != null) detail = 'às ${fmtTime(parseDtKey(d.record!.actionAt))}';
    if (d.status == DoseStatus.snoozed && d.record?.snoozedUntil != null) {
      detail = 'até ${fmtTime(parseDtKey(d.record!.snoozedUntil!))}';
    }
    return Semantics(
      label: '${fmtTime(d.scheduledAt)}, $name, ${prettyDose(d.record?.doseDesc ?? d.med.doseDescription)}, ${doseStatusLabels[d.status]}',
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        borderColor: emphasize ? statusColor.withValues(alpha: 0.45) : null,
        onTap: () => showDoseSheet(context, d),
        child: Row(children: [
          SizedBox(
            // Cresce com a fonte do aparelho para a hora não quebrar em duas linhas.
            width: MediaQuery.textScalerOf(context).scale(50).clamp(54.0, 84.0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtTime(d.scheduledAt),
                  maxLines: 1,
                  softWrap: false,
                  style: context.tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: closed ? t.ink3 : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
              if (showDate) Text(fmtDate(d.scheduledAt).substring(0, 5), style: context.tt.bodySmall),
            ]),
          ),
          MedAvatar(d.med, size: 42, muted: closed),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.titleSmall?.copyWith(
                    fontSize: 15.5,
                    color: closed ? t.ink2 : null,
                    decoration: done ? TextDecoration.lineThrough : null,
                    decorationColor: t.ink3,
                  )),
              const SizedBox(height: 2),
              Text(prettyDose(d.record?.doseDesc ?? d.med.doseDescription), style: context.tt.bodySmall),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                StatusChip(d.status),
                if (detail != null) Text(detail, style: context.tt.bodySmall),
              ]),
            ]),
          ),
          const SizedBox(width: 6),
          _TakeButton(dose: d, closed: closed),
        ]),
      ),
    );
  }
}

class _TakeButton extends StatelessWidget {
  final DoseView dose;
  final bool closed;
  const _TakeButton({required this.dose, required this.closed});

  @override
  Widget build(BuildContext context) {
    if (closed) {
      final taken = dose.status == DoseStatus.taken;
      return SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Icon(taken ? Icons.check_circle_rounded : AppColors.iconForStatus(dose.status),
              size: 30, color: taken ? AppColors.success : context.tones.ink3),
        ),
      );
    }
    return Tooltip(
      message: 'Registrar como tomado',
      child: Material(
        color: context.cs.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => quickTake(context, dose),
          child: SizedBox(width: 48, height: 48, child: Icon(Icons.check_rounded, color: context.cs.onPrimary, size: 26)),
        ),
      ),
    );
  }
}

/// Folha de ações de uma dose.
Future<void> showDoseSheet(BuildContext context, DoseView d) async {
  final app = context.read<AppState>();
  final s = app.settings;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      Widget action(IconData i, String label, Future<void> Function() fn, {Color? color, String? sub}) => ListTile(
            minVerticalPadding: 12,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: (color ?? c.cs.primary).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(i, color: color ?? c.cs.primary, size: 22),
            ),
            title: Text(label),
            subtitle: sub == null ? null : Text(sub),
            onTap: () async {
              Navigator.pop(c);
              await fn();
            },
          );
      final open = d.status != DoseStatus.taken && d.status != DoseStatus.cancelled && d.status != DoseStatus.skipped;
      final notes = [d.med.instructions, d.med.foodNote].whereType<String>().where((x) => x.trim().isNotEmpty).join('\n');
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Row(children: [
                MedAvatar(d.med, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.record?.medName ?? d.med.displayName, style: c.tt.titleLarge),
                    const SizedBox(height: 2),
                    Text('${prettyDose(d.record?.doseDesc ?? d.med.doseDescription)} • ${fmtWeekdayShort(d.scheduledAt)} ${fmtDate(d.scheduledAt).substring(0, 5)} às ${fmtTime(d.scheduledAt)}',
                        style: c.tt.bodySmall),
                    const SizedBox(height: 8),
                    StatusChip(d.status),
                  ]),
                ),
              ]),
            ),
            if (notes.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.tones.surface2, borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: c.cs.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(notes, style: c.tt.bodyMedium)),
                ]),
              ),
            if (d.record != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Text('Registrado em ${fmtDateTime(parseDtKey(d.record!.actionAt))} (${d.record!.source})', style: c.tt.bodySmall),
              ),
            if (open) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () {
                    Navigator.pop(c);
                    quickTake(context, d);
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Tomei agora'),
                ),
              ),
              action(Icons.edit_calendar_rounded, 'Tomei em outro horário', () async {
                final t = await askTime(context, initial: TimeOfDay.fromDateTime(d.scheduledAt), title: 'Que horas você tomou?');
                if (t == null || !context.mounted) return;
                final at = pastTimeNear(d.scheduledAt, t.hour, t.minute);
                if (at == null) {
                  showSnack(context, 'Esse horário ainda não chegou.');
                  return;
                }
                await quickTake(context, d, at: at);
              }),
              action(Icons.snooze_rounded, 'Adiar', () async {
                final m = await showModalBottomSheet<int>(
                  context: context,
                  builder: (c2) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Lembrar de novo em…', style: c2.tt.titleMedium),
                      const SizedBox(height: 8),
                      for (final m in ({s.snoozeMinutes, 15, 30, 60, 120}.toList()..sort()))
                        ListTile(
                          leading: const Icon(Icons.schedule_rounded),
                          title: Text(m < 60 ? '$m minutos' : (m == 60 ? '1 hora' : '${m ~/ 60} horas')),
                          onTap: () => Navigator.pop(c2, m),
                        ),
                    ]),
                  ),
                );
                if (m == null) return;
                final until = await app.snoozeDose(d.med.id!, d.scheduledAt, m);
                if (context.mounted) showSnack(context, 'Vou lembrar de novo às ${fmtTime(until)}.');
              }, color: AppColors.pending, sub: 'O lembrete toca de novo depois'),
              action(Icons.do_not_disturb_on_rounded, 'Não vou tomar', () async {
                await app.skipDose(d.med.id!, d.scheduledAt);
                if (context.mounted) {
                  showSnack(context, 'Registrado como não tomado.', onUndo: () => app.undoDose(d.med.id!, d.scheduledAt));
                }
              }, color: AppColors.danger, sub: 'Fica no histórico como "não tomado"'),
              action(Icons.block_rounded, 'Cancelar só esta dose', () async {
                await app.cancelDose(d.med.id!, d.scheduledAt);
                if (context.mounted) {
                  showSnack(context, 'Dose cancelada.', onUndo: () => app.undoDose(d.med.id!, d.scheduledAt));
                }
              }, color: AppColors.neutral),
            ],
            if (d.record != null)
              action(Icons.undo_rounded, 'Desfazer registro', () async {
                await app.undoDose(d.med.id!, d.scheduledAt);
                if (context.mounted) showSnack(context, 'Registro desfeito. A dose voltou a ficar pendente.');
              }),
          ]),
        ),
      );
    },
  );
}

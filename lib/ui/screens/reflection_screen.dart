import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../data/reflections.dart';

/// Leitura da reflexão do dia, com as dos dias anteriores logo abaixo.
class ReflectionScreen extends StatelessWidget {
  final Reflection reflection;
  final DateTime date;

  const ReflectionScreen({super.key, required this.reflection, required this.date});

  /// Abre a reflexão do dia [day] (padrão: hoje).
  static Future<void> open(BuildContext context, {DateTime? day}) {
    final d = day ?? DateTime.now();
    return Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReflectionScreen(reflection: DailyReflection.forDay(d), date: d),
    ));
  }

  Future<void> _share() => SharePlus.instance.share(ShareParams(
        text: '${reflection.title}\n\n${reflection.body}\n\nReflexão do dia · Meu Remédio',
        subject: reflection.title,
      ));

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final cs = context.cs;
    final today = DateTime.now();
    final isToday = DateUtils.isSameDay(date, today);
    final dateLabel = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(date);
    final previous = DailyReflection.recent(date, days: 7).skip(1).toList();

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: Scaffold(
        body: CustomScrollView(slivers: [
          SliverAppBar(
            pinned: true,
            title: Text(isToday ? 'Reflexão do dia' : 'Reflexão'),
            actions: [
              IconButton(tooltip: 'Compartilhar', onPressed: _share, icon: const Icon(Icons.ios_share_rounded)),
              const SizedBox(width: 4),
            ],
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                      decoration: BoxDecoration(
                        gradient: context.isDark ? AppColors.heroGradient : AppColors.inkHero,
                        borderRadius: BorderRadius.circular(context.isDark ? 28 : 32),
                      ),
                      child: Stack(children: [
                        Positioned(
                          right: -6,
                          top: -18,
                          child: ExcludeSemantics(
                            child: Text('\u201D',
                                style: TextStyle(fontFamily: readingFont, fontSize: 120, height: 1, color: Colors.white.withValues(alpha: 0.12))),
                          ),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(dateLabel.toUpperCase(),
                              style: TextStyle(
                                  fontFamily: appFont,
                                  fontSize: 11.5,
                                  letterSpacing: 1.6,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.8))),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                            ),
                            child: Text(reflection.theme,
                                style: TextStyle(
                                    fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w800, color: context.isDark ? Colors.white : AppColors.lime)),
                          ),
                          const SizedBox(height: 16),
                          Semantics(
                            header: true,
                            child: Text(reflection.title,
                                style: const TextStyle(fontFamily: readingFont, fontSize: 30, height: 1.18, fontWeight: FontWeight.w600, color: Colors.white)),
                          ),
                          const SizedBox(height: 14),
                          Row(children: [
                            Icon(Icons.schedule_rounded, size: 15, color: Colors.white.withValues(alpha: 0.8)),
                            const SizedBox(width: 6),
                            Text('Leitura de ${reflection.readingMinutes} min',
                                style: TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.8))),
                          ]),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 26),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: SelectableText(reflection.body,
                          style: TextStyle(fontFamily: readingFont, fontSize: 19, height: 1.65, fontWeight: FontWeight.w400, color: cs.onSurface)),
                    ),
                    const SizedBox(height: 18),
                    Row(children: [
                      const SizedBox(width: 8),
                      Container(width: 28, height: context.isDark ? 2 : 4, color: context.isDark ? cs.primary : AppColors.lime),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _share,
                        icon: const Icon(Icons.ios_share_rounded, size: 18),
                        label: const Text('Compartilhar'),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        'As reflexões são textos de apoio para o dia a dia e não substituem a orientação de quem cuida da sua saúde.',
                        style: TextStyle(fontFamily: appFont, fontSize: 12.5, height: 1.45, fontWeight: FontWeight.w500, color: t.ink2),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text('Dias anteriores', style: TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface))),
                    const SizedBox(height: 8),
                  ]),
                ),
              ),
            ),
          ),
          SliverList.separated(
            itemCount: previous.length,
            separatorBuilder: (_, __) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Divider(height: 1, color: t.line),
            ),
            itemBuilder: (context, i) {
              final (d, r) = previous[i];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: InkWell(
                    onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(
                      builder: (_) => ReflectionScreen(reflection: r, date: d),
                    )),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      child: Row(children: [
                        SizedBox(
                          width: 52,
                          child: Column(children: [
                            Text(DateFormat('EEE', 'pt_BR').format(d).replaceAll('.', '').toUpperCase(),
                                style: TextStyle(fontFamily: appFont, fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: t.ink3)),
                            Text('${d.day}', style: TextStyle(fontFamily: appFont, fontSize: 22, fontWeight: FontWeight.w800, color: cs.onSurface)),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: readingFont, fontSize: 17, height: 1.25, fontWeight: FontWeight.w600, color: cs.onSurface)),
                            const SizedBox(height: 2),
                            Text(r.theme, style: TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: t.ink2)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: t.ink3),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
          const SliverToBoxAdapter(child: SafeArea(top: false, child: SizedBox(height: 24))),
        ]),
      ),
    );
  }
}

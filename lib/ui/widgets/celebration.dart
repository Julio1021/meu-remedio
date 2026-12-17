import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/phrases.dart';
import '../../data/reflections.dart';
import '../screens/reflection_screen.dart';

// ============================================================ paletas

class _Palette {
  final Color a, b, c, accent;
  const _Palette(this.a, this.b, this.c, this.accent);
}

const _palettes = <_Palette>[
  _Palette(Color(0xFF052E27), Color(0xFF0E7C66), Color(0xFF16A383), Color(0xFF8FF0CF)), // jade
  _Palette(Color(0xFF0B1F4A), Color(0xFF1F5FBF), Color(0xFF39A0E8), Color(0xFF9FDBFF)), // oceano
  _Palette(Color(0xFF4A1238), Color(0xFFC2413A), Color(0xFFF29A3D), Color(0xFFFFD27A)), // pôr do sol
  _Palette(Color(0xFF261A55), Color(0xFF6A4BC4), Color(0xFFB57BE0), Color(0xFFE7CCFF)), // lavanda
  _Palette(Color(0xFF070B22), Color(0xFF1C2458), Color(0xFF3E3F8F), Color(0xFFFFE9A8)), // noite
  _Palette(Color(0xFF5A1426), Color(0xFFD24A5F), Color(0xFFF58A6E), Color(0xFFFFD1C2)), // coral
  _Palette(Color(0xFF0D2A1A), Color(0xFF2F7A47), Color(0xFF7CB342), Color(0xFFE2F7A6)), // floresta
  _Palette(Color(0xFF2A2B6B), Color(0xFFC0619B), Color(0xFFFFB38A), Color(0xFFFFF0C9)), // aurora
];

const celebrationBackgrounds = 6;
const celebrationTextStyles = 5;

// =============================================================== rota

/// Mostra a comemoração com a frase animada e, se houver, a reflexão do dia.
/// Fecha sozinha depois do tempo de leitura, ao tocar fora ou em Continuar.
Future<void> showCelebration(
  NavigatorState nav, {
  required Phrase phrase,
  required String headline,
  String? detail,
  VoidCallback? onUndo,
  bool reduceMotion = false,
  Reflection? reflection,
  VoidCallback? onReflectionOpened,
  int? background,
  int? textStyle,
  int? palette,
}) {
  final r = math.Random();
  HapticFeedback.mediumImpact();
  return nav.push(PageRouteBuilder(
    opaque: false,
    barrierDismissible: false,
    transitionDuration: Duration(milliseconds: reduceMotion ? 1 : 380),
    reverseTransitionDuration: Duration(milliseconds: reduceMotion ? 1 : 320),
    pageBuilder: (_, __, ___) => CelebrationScreen(
      phrase: phrase,
      headline: headline,
      detail: detail,
      onUndo: onUndo,
      reduceMotion: reduceMotion,
      reflection: reflection,
      onReflectionOpened: onReflectionOpened,
      background: background ?? r.nextInt(celebrationBackgrounds),
      textStyle: textStyle ?? r.nextInt(celebrationTextStyles),
      palette: palette ?? r.nextInt(_palettes.length),
    ),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    ),
  ));
}

class CelebrationScreen extends StatefulWidget {
  final Phrase phrase;
  final String headline;
  final String? detail;
  final VoidCallback? onUndo;
  final bool reduceMotion;
  final Reflection? reflection;
  final VoidCallback? onReflectionOpened;
  final int background;
  final int textStyle;
  final int palette;

  /// Dia mostrado na assinatura da frase (padrão: hoje).
  final DateTime? date;

  const CelebrationScreen({
    super.key,
    required this.phrase,
    required this.headline,
    this.detail,
    this.onUndo,
    this.reduceMotion = false,
    this.reflection,
    this.onReflectionOpened,
    required this.background,
    required this.textStyle,
    required this.palette,
    this.date,
  });

  @override
  State<CelebrationScreen> createState() => _CelebrationScreenState();
}

class _CelebrationScreenState extends State<CelebrationScreen> with TickerProviderStateMixin {
  late final AnimationController _intro; // entrada da frase
  late final AnimationController _loop; // fundo e brilho contínuos
  late final AnimationController _life; // tempo até fechar sozinha
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final words = widget.phrase.text.split(' ').length;
    final introMs = (900 + words * 110).clamp(1300, 2600);
    _intro = AnimationController(vsync: this, duration: Duration(milliseconds: introMs));
    _loop = AnimationController(vsync: this, duration: const Duration(seconds: 14));
    // Tempo de leitura: ~4 s + 0,25 s por palavra, e mais 3 s com o cartão
    // da reflexão (para dar tempo de decidir se quer ler).
    final extra = widget.reflection == null ? 0 : 3000;
    _life = AnimationController(vsync: this, duration: Duration(milliseconds: introMs + 4000 + words * 250 + extra));
    if (widget.reduceMotion) {
      _intro.value = 1;
    } else {
      _intro.forward();
      _loop.repeat();
    }
    _life.forward().whenComplete(_close);
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    _life.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  Future<void> _openReflection() async {
    final r = widget.reflection;
    if (r == null) return;
    _life.stop(); // não fecha enquanto a pessoa lê
    widget.onReflectionOpened?.call();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReflectionScreen(reflection: r, date: widget.date ?? DateTime.now()),
    ));
    if (!mounted) return;
    _close(); // quem leu a reflexão já viu a frase: volta direto para o app
  }

  Animation<double> _seg(double a, double b) => CurvedAnimation(parent: _intro, curve: Interval(a, b, curve: Curves.easeOut));

  @override
  Widget build(BuildContext context) {
    final pal = _palettes[widget.palette % _palettes.length];
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 700;
    final phraseStyle = TextStyle(
      fontFamily: readingFont,
      color: Colors.white,
      fontSize: size.width < 360 ? 25 : (compact ? 27 : 30),
      height: 1.3,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.2,
    );
    final date = widget.date ?? DateTime.now();
    final reflection = widget.reflection;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: pal.a,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(
                child: CustomPaint(painter: _BackgroundPainter(_loop, widget.background, pal, widget.reduceMotion)),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // ------------------------------------------- recibo
                    _Receipt(
                      intro: _intro,
                      life: _life,
                      headline: widget.headline,
                      detail: widget.detail,
                      checkColor: pal.b,
                      onClose: _close,
                    ),
                    // ------------------------------------------- frase
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: box.maxHeight),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const SizedBox(height: 12),
                              FadeTransition(
                                opacity: _seg(0.1, 0.4),
                                child: _Eyebrow(text: widget.phrase.category, color: pal.accent),
                              ),
                              SizedBox(height: compact ? 6 : 10),
                              FadeTransition(
                                opacity: _seg(0.05, 0.35),
                                child: ExcludeSemantics(
                                  child: Text('\u201C',
                                      style: TextStyle(
                                        fontFamily: readingFont,
                                        fontSize: compact ? 64 : 84,
                                        height: 0.9,
                                        color: pal.accent.withValues(alpha: 0.9),
                                        fontWeight: FontWeight.w600,
                                      )),
                                ),
                              ),
                              Semantics(
                                liveRegion: true,
                                label: widget.phrase.text,
                                child: ExcludeSemantics(
                                  child: AnimatedPhrase(
                                    text: widget.phrase.text,
                                    style: phraseStyle,
                                    mode: widget.textStyle,
                                    intro: _intro,
                                    loop: _loop,
                                    accent: pal.accent,
                                    still: widget.reduceMotion,
                                  ),
                                ),
                              ),
                              SizedBox(height: compact ? 14 : 22),
                              FadeTransition(
                                opacity: _seg(0.55, 0.9),
                                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Container(width: 18, height: 1.5, color: pal.accent.withValues(alpha: 0.7)),
                                  const SizedBox(width: 10),
                                  Text(_signature(date),
                                      style: TextStyle(
                                        fontFamily: appFont,
                                        fontSize: 12.5,
                                        letterSpacing: 0.3,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withValues(alpha: 0.72),
                                      )),
                                ]),
                              ),
                              const SizedBox(height: 12),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    // --------------------------------------- reflexão
                    if (reflection != null) ...[
                      FadeTransition(
                        opacity: _seg(0.45, 0.85),
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(_seg(0.45, 0.95)),
                          child: _ReflectionCard(reflection: reflection, accent: pal.accent, onTap: _openReflection),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    // ----------------------------------------- ações
                    Row(children: [
                      if (widget.onUndo != null)
                        _PillButton(
                          label: 'Desfazer',
                          icon: Icons.undo_rounded,
                          onTap: () {
                            widget.onUndo!();
                            _close();
                          },
                        ),
                      const Spacer(),
                      _PillButton(label: 'Continuar', filled: true, ink: pal.a, onTap: _close),
                    ]),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static const _weekdays = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];
  static const _months = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

  static String _signature(DateTime d) => 'Meu Remédio  ·  ${_weekdays[d.weekday - 1]}, ${d.day} de ${_months[d.month - 1]}';
}

// ========================================================= recibo

/// Linha compacta no topo: selo animado, o que foi registrado e o tempo
/// restante até a tela fechar sozinha.
class _Receipt extends StatelessWidget {
  final Animation<double> intro;
  final Animation<double> life;
  final String headline;
  final String? detail;
  final Color checkColor;
  final VoidCallback onClose;

  const _Receipt({
    required this.intro,
    required this.life,
    required this.headline,
    required this.detail,
    required this.checkColor,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _CheckBadge(progress: intro, color: checkColor, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: appFont, color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
            if (detail != null)
              Text(detail!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.78), fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        ),
        IconButton(
          tooltip: 'Fechar',
          onPressed: onClose,
          icon: Icon(Icons.close_rounded, color: Colors.white.withValues(alpha: 0.85)),
        ),
      ]),
      const SizedBox(height: 10),
      AnimatedBuilder(
        animation: life,
        builder: (_, __) => ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: 1 - life.value,
            minHeight: 2,
            color: Colors.white.withValues(alpha: 0.7),
            backgroundColor: Colors.white.withValues(alpha: 0.14),
          ),
        ),
      ),
    ]);
  }
}

/// Rótulo da categoria entre dois fios.
class _Eyebrow extends StatelessWidget {
  final String text;
  final Color color;
  const _Eyebrow({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final line = Container(width: 26, height: 1, color: color.withValues(alpha: 0.55));
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      line,
      const SizedBox(width: 10),
      Text(text.toUpperCase(),
          style: TextStyle(fontFamily: appFont, color: color, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 2.4)),
      const SizedBox(width: 10),
      line,
    ]);
  }
}

/// Cartão translúcido com a reflexão do dia.
class _ReflectionCard extends StatelessWidget {
  final Reflection reflection;
  final Color accent;
  final VoidCallback onTap;
  const _ReflectionCard({required this.reflection, required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Reflexão do dia: ${reflection.title}. Toque para ler.',
      child: ExcludeSemantics(
        child: Material(
          color: Colors.white.withValues(alpha: 0.11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.auto_stories_outlined, size: 15, color: accent),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('REFLEXÃO DO DIA  ·  ${reflection.theme.toUpperCase()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: appFont, color: accent, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text(reflection.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: readingFont, color: Colors.white, fontSize: 19, height: 1.25, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(reflection.lead,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: appFont, color: Colors.white.withValues(alpha: 0.78), fontSize: 13, height: 1.4, fontWeight: FontWeight.w500)),
                  ]),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão em pílula da comemoração (vazado ou cheio).
class _PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool filled;
  final Color? ink;
  final VoidCallback onTap;
  const _PillButton({required this.label, required this.onTap, this.icon, this.filled = false, this.ink});

  @override
  Widget build(BuildContext context) {
    final fg = filled ? (ink ?? Colors.black) : Colors.white;
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
      Text(label, style: TextStyle(fontFamily: appFont, color: fg, fontSize: 15, fontWeight: FontWeight.w800)),
    ]);
    final shape = const StadiumBorder();
    return filled
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: fg,
              minimumSize: const Size(0, 50),
              padding: const EdgeInsets.symmetric(horizontal: 26),
              shape: shape,
            ),
            child: child,
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: fg,
              minimumSize: const Size(0, 50),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
              shape: shape,
            ),
            child: child,
          );
  }
}

// ======================================================== selo de "feito"

class _CheckBadge extends StatelessWidget {
  final Animation<double> progress;
  final Color color;
  final double size;
  const _CheckBadge({required this.progress, required this.color, this.size = 78});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: progress,
        builder: (_, __) {
          final p = progress.value;
          final pop = Curves.elasticOut.transform((p / 0.45).clamp(0.0, 1.0));
          final draw = Curves.easeOut.transform(((p - 0.12) / 0.3).clamp(0.0, 1.0));
          return Transform.scale(
            scale: 0.4 + 0.6 * pop,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.3 * pop), blurRadius: size * 0.35, spreadRadius: size * 0.04)],
              ),
              child: CustomPaint(painter: _CheckPainter(draw, color)),
            ),
          );
        },
      );
}

class _CheckPainter extends CustomPainter {
  final double t;
  final Color color;
  _CheckPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width * 0.28, s.height * 0.52)
      ..lineTo(s.width * 0.44, s.height * 0.67)
      ..lineTo(s.width * 0.73, s.height * 0.36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * t),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter o) => o.t != t || o.color != color;
}

// ===================================================== frase animada

/// Frase com 5 estilos de entrada e um brilho contínuo depois (nunca fica
/// totalmente parada): subir, máquina de escrever, pulo, foco e onda.
class AnimatedPhrase extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int mode;
  final Animation<double> intro;
  final Animation<double> loop;
  final Color accent;
  final bool still;

  const AnimatedPhrase({
    super.key,
    required this.text,
    required this.style,
    required this.mode,
    required this.intro,
    required this.loop,
    required this.accent,
    this.still = false,
  });

  @override
  Widget build(BuildContext context) {
    final words = text.split(' ');
    return AnimatedBuilder(
      animation: Listenable.merge([intro, loop]),
      builder: (context, _) {
        final p = intro.value;
        final l = loop.value;
        Widget body;
        if (mode % celebrationTextStyles == 1) {
          body = _typewriter(p, l);
        } else if (mode % celebrationTextStyles == 4) {
          body = _wave(words, p, l);
        } else {
          body = Wrap(
            alignment: WrapAlignment.center,
            runSpacing: 2,
            children: [
              for (var i = 0; i < words.length; i++) _word(words[i], i, words.length, p),
            ],
          );
        }
        if (still) return body;
        // Vida depois da entrada: flutuação suave + brilho que percorre o texto.
        final float = math.sin(l * 2 * math.pi * 2) * 3;
        final shine = (l * 3) % 1.0;
        return Transform.translate(
          offset: Offset(0, float),
          child: ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.white, Color.lerp(Colors.white, accent, 0.65)!, Colors.white],
              stops: [
                (shine - 0.18).clamp(0.0, 1.0),
                shine.clamp(0.0, 1.0),
                (shine + 0.18).clamp(0.0, 1.0),
              ],
            ).createShader(r),
            child: body,
          ),
        );
      },
    );
  }

  double _local(int i, int n, double p, {double span = 0.35}) {
    final start = n <= 1 ? 0.0 : (1 - span) * i / (n - 1);
    return ((p - start) / span).clamp(0.0, 1.0);
  }

  Widget _word(String w, int i, int n, double p) {
    final t = _local(i, n, p);
    final label = Text('$w ', style: style);
    switch (mode % celebrationTextStyles) {
      case 0: // subir
        final e = Curves.easeOutCubic.transform(t);
        return Opacity(opacity: e, child: Transform.translate(offset: Offset(0, 22 * (1 - e)), child: label));
      case 2: // pulo
        final e = Curves.elasticOut.transform(t);
        return Opacity(
          opacity: Curves.easeOut.transform(t),
          child: Transform.scale(scale: 0.3 + 0.7 * e, child: label),
        );
      default: // foco (desfocado → nítido)
        final e = Curves.easeOut.transform(t);
        final blur = 10 * (1 - e);
        return Opacity(
          opacity: e,
          child: blur < 0.2
              ? label
              : ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: label),
        );
    }
  }

  Widget _typewriter(double p, double l) {
    final n = text.length;
    final shown = (Curves.easeInOut.transform(p) * n).round().clamp(0, n);
    final cursorOn = p < 1 || (l * 14) % 1 < 0.5;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: text.substring(0, shown), style: style),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: 3,
            height: (style.fontSize ?? 28) * 0.95,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: cursorOn ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        // O restante fica invisível para o texto não "pular" de linha.
        TextSpan(text: text.substring(shown), style: style.copyWith(color: Colors.transparent, shadows: const [])),
      ]),
      textAlign: TextAlign.center,
    );
  }

  Widget _wave(List<String> words, double p, double l) {
    final chars = text.length;
    var k = 0;
    return Wrap(
      alignment: WrapAlignment.center,
      runSpacing: 2,
      children: [
        for (final w in words)
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (final ch in '$w '.split(''))
              Builder(builder: (_) {
                final i = k++;
                final t = ((p - 0.7 * i / chars) / 0.3).clamp(0.0, 1.0);
                final e = Curves.easeOutBack.transform(t);
                final wave = still ? 0.0 : math.sin(l * 2 * math.pi * 3 + i * 0.45) * 2.2 * t;
                return Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(0, 26 * (1 - e) + wave), child: Text(ch, style: style)),
                );
              }),
          ]),
      ],
    );
  }
}

// ========================================================== fundos

class _BackgroundPainter extends CustomPainter {
  final Animation<double> loop;
  final int kind;
  final _Palette pal;
  final bool still;
  _BackgroundPainter(this.loop, this.kind, this.pal, this.still) : super(repaint: loop);

  static final _seeds = List.generate(40, (i) {
    final r = math.Random(i * 97 + 11);
    return [r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()];
  });

  @override
  void paint(Canvas canvas, Size s) {
    final t = still ? 0.25 : loop.value; // 0..1 a cada 14 s
    final rect = Offset.zero & s;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1 + math.sin(t * 2 * math.pi) * 0.3, -1),
          end: Alignment(1, 1 + math.cos(t * 2 * math.pi) * 0.3),
          colors: [pal.a, pal.b, pal.c],
          stops: const [0, 0.6, 1],
        ).createShader(rect),
    );
    switch (kind % celebrationBackgrounds) {
      case 0:
        _aurora(canvas, s, t);
      case 1:
        _rays(canvas, s, t);
      case 2:
        _bubbles(canvas, s, t);
      case 3:
        _petals(canvas, s, t);
      case 4:
        _waves(canvas, s, t);
      default:
        _sparkles(canvas, s, t);
    }
    // Véu escuro no centro para a frase sempre ter contraste.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.black.withValues(alpha: 0.22), Colors.black.withValues(alpha: 0.0)],
          radius: 0.75,
        ).createShader(rect),
    );
  }

  void _blob(Canvas c, Offset o, double r, Color color) => c.drawCircle(
        o,
        r,
        Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: r)),
      );

  void _aurora(Canvas c, Size s, double t) {
    final a = t * 2 * math.pi;
    _blob(c, Offset(s.width * (0.3 + 0.25 * math.sin(a)), s.height * (0.25 + 0.1 * math.cos(a * 2))), s.width * 0.8, pal.c.withValues(alpha: 0.55));
    _blob(c, Offset(s.width * (0.75 + 0.2 * math.cos(a)), s.height * (0.6 + 0.12 * math.sin(a))), s.width * 0.7, pal.accent.withValues(alpha: 0.3));
    _blob(c, Offset(s.width * (0.2 + 0.2 * math.cos(a * 2)), s.height * (0.85 + 0.05 * math.sin(a))), s.width * 0.6, pal.b.withValues(alpha: 0.6));
  }

  void _rays(Canvas c, Size s, double t) {
    final center = Offset(s.width / 2, s.height * 1.05);
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.07);
    const n = 18;
    for (var i = 0; i < n; i++) {
      final a = -math.pi + (i / n) * math.pi + t * 2 * math.pi / 6;
      final a2 = a + math.pi / n * 0.55;
      final r = s.height * 1.3;
      final p = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r)
        ..lineTo(center.dx + math.cos(a2) * r, center.dy + math.sin(a2) * r)
        ..close();
      c.drawPath(p, paint);
    }
    _blob(c, center.translate(0, -s.height * 0.1), s.width * 0.9, pal.accent.withValues(alpha: 0.45));
  }

  void _bubbles(Canvas c, Size s, double t) {
    for (final v in _seeds) {
      final speed = 0.5 + v[2];
      final y = (1.1 - ((t * speed + v[1]) % 1.0) * 1.3) * s.height;
      final x = v[0] * s.width + math.sin(t * 2 * math.pi * 2 + v[3] * 6) * 14;
      final r = 6 + v[4] * 26;
      c.drawCircle(Offset(x, y), r, Paint()..color = Colors.white.withValues(alpha: 0.03 + v[3] * 0.06));
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.08 + v[4] * 0.08),
      );
    }
  }

  void _petals(Canvas c, Size s, double t) {
    final colors = [pal.accent, Colors.white, pal.c, const Color(0xFFFFC2D1)];
    for (var i = 0; i < _seeds.length; i++) {
      final v = _seeds[i];
      final speed = 0.6 + v[2] * 0.8;
      final y = (((t * speed + v[1]) % 1.0) * 1.2 - 0.1) * s.height;
      final x = v[0] * s.width + math.sin(t * 2 * math.pi * 1.5 + v[3] * 6) * 30;
      c.save();
      c.translate(x, y);
      c.rotate(t * 2 * math.pi * (v[4] - 0.5) * 3 + v[3] * 6);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 8 + v[4] * 8, height: 4 + v[3] * 4),
          Paint()..color = colors[i % colors.length].withValues(alpha: 0.45 + v[4] * 0.35));
      c.restore();
    }
  }

  void _waves(Canvas c, Size s, double t) {
    for (var k = 0; k < 4; k++) {
      final baseY = s.height * (0.62 + k * 0.1);
      final amp = 16.0 + k * 6;
      final phase = t * 2 * math.pi * (k.isEven ? 1 : -1) + k;
      final path = Path()..moveTo(0, s.height);
      for (var x = 0.0; x <= s.width + 8; x += 8) {
        path.lineTo(x, baseY + math.sin(x / s.width * 2 * math.pi * (1.2 + k * 0.3) + phase) * amp);
      }
      path
        ..lineTo(s.width, s.height)
        ..close();
      c.drawPath(path, Paint()..color = Color.lerp(pal.c, pal.accent, k / 4)!.withValues(alpha: 0.18 + k * 0.05));
    }
  }

  void _sparkles(Canvas c, Size s, double t) {
    _blob(c, Offset(s.width * 0.8, s.height * 0.15), s.width * 0.6, pal.c.withValues(alpha: 0.4));
    for (final v in _seeds) {
      final tw = 0.5 + 0.5 * math.sin(t * 2 * math.pi * (2 + v[2] * 3) + v[3] * 6);
      final o = Offset(v[0] * s.width, v[1] * s.height);
      final r = 1.2 + v[4] * 2.4;
      final p = Paint()..color = pal.accent.withValues(alpha: 0.25 + 0.65 * tw);
      c.drawCircle(o, r, p);
      if (v[4] > 0.7) {
        final l = r * 4 * tw;
        final line = Paint()
          ..color = Colors.white.withValues(alpha: 0.6 * tw)
          ..strokeWidth = 1.2;
        c.drawLine(o.translate(-l, 0), o.translate(l, 0), line);
        c.drawLine(o.translate(0, -l), o.translate(0, l), line);
      }
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter o) => o.kind != kind || o.pal != pal || o.still != still;
}

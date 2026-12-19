import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Cores da água (as mesmas do lembrete na notificação).
class WaterColors {
  static const light = Color(0xFF7DD8FF);
  static const deep = Color(0xFF1D8FD1);
  static const ink = Color(0xFF0B5E8E);
}

/// Copo de água vivo: ondas em movimento, bolhas subindo e a água subindo
/// suave até o nível do dia. A cada [drops] novo, uma gota cai no copo.
class WaterGlass extends StatefulWidget {
  final double fraction;
  final double width;
  final double height;
  final int drops;
  final bool animate;

  /// Ondas o tempo todo (tela da água). Desligado, as ondas só mexem por
  /// alguns segundos depois de um gole (cartão da tela Hoje, poupa bateria).
  final bool ambient;
  const WaterGlass({
    super.key,
    required this.fraction,
    this.width = 150,
    this.height = 200,
    this.drops = 0,
    this.animate = true,
    this.ambient = true,
  });

  @override
  State<WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<WaterGlass> with TickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  late final AnimationController _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late double _from = widget.fraction;
  late double _to = widget.fraction;
  late final AnimationController _fill = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), value: 1);

  Timer? _burstTimer;

  @override
  void initState() {
    super.initState();
    _startWaves();
  }

  void _startWaves() {
    _burstTimer?.cancel();
    if (!widget.animate) {
      _wave.stop();
      return;
    }
    if (!_wave.isAnimating) _wave.repeat();
    if (!widget.ambient) _burstTimer = Timer(const Duration(milliseconds: 3200), () => _wave.stop());
  }

  @override
  void didUpdateWidget(WaterGlass old) {
    super.didUpdateWidget(old);
    if (old.fraction != widget.fraction) {
      _from = _current;
      _to = widget.fraction;
      if (widget.animate) {
        _fill.forward(from: 0);
      } else {
        _fill.value = 1;
      }
    }
    if (old.drops != widget.drops && widget.animate) _drop.forward(from: 0);
    if (old.animate != widget.animate || old.ambient != widget.ambient || old.fraction != widget.fraction || old.drops != widget.drops) {
      _startWaves();
    }
  }

  double get _current => _from + (_to - _from) * Curves.easeOutBack.transform(_fill.value).clamp(0, 1.08);

  @override
  void dispose() {
    _burstTimer?.cancel();
    _wave.dispose();
    _drop.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_wave, _drop, _fill]),
          builder: (context, _) => CustomPaint(
            size: Size(widget.width, widget.height),
            painter: _GlassPainter(
              fraction: _current.clamp(0, 1).toDouble(),
              phase: _wave.value,
              drop: _drop.isAnimating ? _drop.value : -1,
              outline: context.isDark ? Colors.white.withValues(alpha: 0.85) : AppColors.ink,
              glass: context.isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white,
            ),
          ),
        ),
      );
}

class _GlassPainter extends CustomPainter {
  final double fraction;
  final double phase;
  final double drop;
  final Color outline;
  final Color glass;
  _GlassPainter({required this.fraction, required this.phase, required this.drop, required this.outline, required this.glass});

  Path _shape(Size s) {
    final w = s.width, h = s.height;
    final top = h * 0.10, bottom = h * 0.96;
    final inset = w * 0.12;
    final r = w * 0.10;
    return Path()
      ..moveTo(w * 0.04, top)
      ..lineTo(w * 0.96, top)
      ..lineTo(w - inset, bottom - r)
      ..quadraticBezierTo(w - inset - 2, bottom, w - inset - r, bottom)
      ..lineTo(inset + r, bottom)
      ..quadraticBezierTo(inset + 2, bottom, inset, bottom - r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shape = _shape(s);
    canvas.drawPath(shape, Paint()..color = glass);

    final top = h * 0.10, bottom = h * 0.96;
    final level = bottom - (bottom - top - h * 0.04) * fraction;
    final t = phase * math.pi * 2;

    canvas.save();
    canvas.clipPath(shape);
    if (fraction > 0) {
      // Onda de trás, mais clara.
      final back = Path()..moveTo(0, h);
      for (double x = 0; x <= w; x += 3) {
        back.lineTo(x, level + 5 * math.sin(x / w * 2 * math.pi * 1.2 + t + 1.6));
      }
      back
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(back, Paint()..color = WaterColors.light.withValues(alpha: 0.55));

      final front = Path()..moveTo(0, h);
      for (double x = 0; x <= w; x += 3) {
        front.lineTo(x, level + 6 * math.sin(x / w * 2 * math.pi + t));
      }
      front
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        front,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [WaterColors.light, WaterColors.deep],
          ).createShader(Rect.fromLTWH(0, level, w, bottom - level + 1)),
      );

      // Bolhas subindo.
      final bubble = Paint()..color = Colors.white.withValues(alpha: 0.6);
      const seeds = [0.22, 0.48, 0.71, 0.35, 0.6];
      for (var i = 0; i < seeds.length; i++) {
        final p = (phase * (0.8 + i * 0.17) + seeds[i]) % 1;
        final y = bottom - (bottom - level) * p;
        if (y < level + 8) continue;
        final x = w * (0.25 + 0.5 * seeds[(i + 2) % seeds.length]) + 4 * math.sin(t * 2 + i);
        canvas.drawCircle(Offset(x, y), 2.5 + (i % 3), bubble);
      }

      // Ondulação quando a gota cai.
      if (drop > 0.55) {
        final k = (drop - 0.55) / 0.45;
        final ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: (1 - k) * 0.9);
        canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, level + 2), width: 20 + 70 * k, height: 6 + 10 * k), ring);
      }
    }
    // Brilho do vidro.
    canvas.drawLine(
      Offset(w * 0.2, h * 0.2),
      Offset(w * 0.26, h * 0.78),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Gota caindo.
    if (drop >= 0 && drop <= 0.6) {
      final k = Curves.easeIn.transform(drop / 0.6);
      final y = -h * 0.05 + (level - 6 + h * 0.05) * k;
      _drawDrop(canvas, Offset(w / 2, y), w * 0.07);
    }

    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round
        ..color = outline,
    );
  }

  void _drawDrop(Canvas c, Offset o, double r) {
    final p = Path()
      ..moveTo(o.dx, o.dy - r * 1.8)
      ..quadraticBezierTo(o.dx + r * 1.1, o.dy - r * 0.2, o.dx + r, o.dy + r * 0.3)
      ..arcToPoint(Offset(o.dx - r, o.dy + r * 0.3), radius: Radius.circular(r))
      ..quadraticBezierTo(o.dx - r * 1.1, o.dy - r * 0.2, o.dx, o.dy - r * 1.8)
      ..close();
    c.drawPath(p, Paint()..color = WaterColors.deep);
  }

  @override
  bool shouldRepaint(_GlassPainter o) =>
      o.fraction != fraction || o.phase != phase || o.drop != drop || o.outline != outline || o.glass != glass;
}

/// Chuva de confete para comemorar a meta batida.
class WaterConfetti extends StatefulWidget {
  final VoidCallback onDone;
  const WaterConfetti({super.key, required this.onDone});

  @override
  State<WaterConfetti> createState() => _WaterConfettiState();
}

class _WaterConfettiState extends State<WaterConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..forward().whenComplete(widget.onDone);
  final _rnd = math.Random();
  late final _bits = List.generate(
    70,
    (i) => (
      x: _rnd.nextDouble(),
      speed: 0.6 + _rnd.nextDouble() * 0.8,
      sway: _rnd.nextDouble() * math.pi * 2,
      size: 5 + _rnd.nextDouble() * 7,
      color: const [AppColors.limeNeon, WaterColors.light, WaterColors.deep, AppColors.ink, Colors.white][i % 5],
      drop: i % 3 == 0,
    ),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(_c.value, _bits),
          ),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  final List<({double x, double speed, double sway, double size, Color color, bool drop})> bits;
  _ConfettiPainter(this.t, this.bits);

  @override
  void paint(Canvas canvas, Size s) {
    final fade = t > 0.8 ? (1 - t) / 0.2 : 1.0;
    for (final b in bits) {
      final y = -20 + (s.height + 40) * (t * b.speed);
      final x = s.width * b.x + 22 * math.sin(t * 8 + b.sway);
      final p = Paint()..color = b.color.withValues(alpha: fade.clamp(0, 1).toDouble());
      if (b.drop) {
        canvas.drawCircle(Offset(x, y), b.size / 2, p);
      } else {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(t * 10 + b.sway);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * 0.5), const Radius.circular(2)), p);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}

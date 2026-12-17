import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// =================================================================== tempo

/// Permite fixar o horário e o instante da animação (usado nos prints).
class LandscapeDebug {
  static DateTime? fixedTime;
  static double? frozenSeconds;
}

/// Nascer e pôr do sol aproximados para o Sudeste do Brasil (latitude
/// ~-23°), pela declinação solar do dia do ano. Retorna horas decimais.
(double, double) sunTimes(DateTime d, {double latitude = -22.8}) {
  final n = d.difference(DateTime(d.year, 1, 1)).inDays + 1;
  final decl = 23.44 * math.sin(2 * math.pi * (284 + n) / 365) * math.pi / 180;
  final lat = latitude * math.pi / 180;
  final cosW = (-math.tan(lat) * math.tan(decl)).clamp(-1.0, 1.0);
  final halfDay = math.acos(cosW) * 180 / math.pi / 15;
  const noon = 12.05;
  return (noon - halfDay, noon + halfDay);
}

// ================================================================== paleta

/// Cores do céu e das colinas em cada momento do dia.
class SkyPalette {
  final Color top, mid, horizon, hillFar, hillMid, glow;
  final double night; // 0 dia … 1 noite (estrelas, lua, vaga-lumes)
  final double warmth; // 0 … 1 (tons de nascer/pôr do sol)
  const SkyPalette(this.top, this.mid, this.horizon, this.hillFar, this.hillMid, this.glow, this.night, this.warmth);

  /// Céu escuro o bastante para texto branco por cima.
  bool get darkSky => top.computeLuminance() < 0.18;

  static SkyPalette lerp(SkyPalette a, SkyPalette b, double t) => SkyPalette(
        Color.lerp(a.top, b.top, t)!,
        Color.lerp(a.mid, b.mid, t)!,
        Color.lerp(a.horizon, b.horizon, t)!,
        Color.lerp(a.hillFar, b.hillFar, t)!,
        Color.lerp(a.hillMid, b.hillMid, t)!,
        Color.lerp(a.glow, b.glow, t)!,
        a.night + (b.night - a.night) * t,
        a.warmth + (b.warmth - a.warmth) * t,
      );

  static const _night = SkyPalette(Color(0xFF0A1028), Color(0xFF18224A), Color(0xFF2C3A68), Color(0xFF1C2944),
      Color(0xFF132238), Color(0x55C9D6FF), 1, 0);
  static const _predawn = SkyPalette(Color(0xFF1D2050), Color(0xFF4A3F7C), Color(0xFFC77FA2), Color(0xFF3D4A6C),
      Color(0xFF2B3A56), Color(0x66FFB3C7), 0.55, 0.6);
  static const _dawn = SkyPalette(Color(0xFF5A8FD8), Color(0xFFF2B6A4), Color(0xFFFFD9A0), Color(0xFF79AC9C),
      Color(0xFF3F8C78), Color(0x99FFD08A), 0, 1);
  static const _morning = SkyPalette(Color(0xFF4AA2EA), Color(0xFF9AD3F6), Color(0xFFE8F7FF), Color(0xFF8DCAB4),
      Color(0xFF4CAE8E), Color(0x88FFF4C2), 0, 0.1);
  static const _midday = SkyPalette(Color(0xFF2D8EE6), Color(0xFF7DC3F5), Color(0xFFD7EFFF), Color(0xFF86C8AE),
      Color(0xFF3DA684), Color(0x88FFFBE0), 0, 0);
  static const _afternoon = SkyPalette(Color(0xFF4A8FDA), Color(0xFFAFCDEE), Color(0xFFFFE5B5), Color(0xFF8EBFA1),
      Color(0xFF4E9F80), Color(0x99FFE0A0), 0, 0.45);
  static const _sunset = SkyPalette(Color(0xFF39508F), Color(0xFFE8846A), Color(0xFFFFC173), Color(0xFF6E7E85),
      Color(0xFF3B5D62), Color(0xAAFFB066), 0.1, 1);
  static const _dusk = SkyPalette(Color(0xFF1B2155), Color(0xFF5B3F7F), Color(0xFFD9789B), Color(0xFF3A3F63),
      Color(0xFF253451), Color(0x66FF9EC0), 0.6, 0.6);

  /// Paleta para o horário [now], com transições suaves entre os momentos.
  static SkyPalette at(DateTime now) {
    final (sr, ss) = sunTimes(now);
    final h = now.hour + now.minute / 60 + now.second / 3600;
    final keys = <(double, SkyPalette)>[
      (sr - 1.6, _night),
      (sr - 0.5, _predawn),
      (sr + 0.4, _dawn),
      (sr + 1.8, _morning),
      (12.0, _midday),
      (ss - 1.8, _afternoon),
      (ss - 0.1, _sunset),
      (ss + 0.7, _dusk),
      (ss + 1.5, _night),
    ];
    if (h <= keys.first.$1 || h >= keys.last.$1) return _night;
    for (var i = 0; i < keys.length - 1; i++) {
      final (h0, p0) = keys[i];
      final (h1, p1) = keys[i + 1];
      if (h >= h0 && h <= h1) {
        final t = ((h - h0) / (h1 - h0)).clamp(0.0, 1.0);
        return lerp(p0, p1, Curves.easeInOut.transform(t));
      }
    }
    return _midday;
  }
}

// ================================================================= flores

enum FlowerState { bud, bloom, missed }

/// Uma flor do "jardim do dia": cada dose de hoje é uma flor.
class FlowerSpec {
  final String key;
  final int color;
  final FlowerState state;
  const FlowerSpec(this.key, this.color, this.state);
}

// ================================================================ widget

/// Paisagem viva: céu que acompanha o horário real (nascer e pôr do sol),
/// sol ou lua no arco do dia, nuvens, revoadas de pássaros, estrelas e
/// vaga-lumes à noite, colinas e um jardim em que cada dose de hoje é uma
/// flor que desabrocha quando é tomada.
class LivingLandscape extends StatefulWidget {
  final double height;
  final Color groundColor; // cor da colina da frente (= fundo da tela)
  final List<FlowerSpec> flowers;
  final bool celebrate; // todas as doses tomadas: revoada especial
  final bool animate;
  final Widget? child;

  const LivingLandscape({
    super.key,
    required this.height,
    required this.groundColor,
    this.flowers = const [],
    this.celebrate = false,
    this.animate = true,
    this.child,
  });

  @override
  State<LivingLandscape> createState() => _LivingLandscapeState();
}

class _LivingLandscapeState extends State<LivingLandscape> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _clock = ValueNotifier<double>(0);
  final _world = _World();
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _world.seedBlooms(widget.flowers, 0, instant: true);
    if (widget.animate && LandscapeDebug.frozenSeconds == null) _ticker.start();
    _clock.value = LandscapeDebug.frozenSeconds ?? 0;
  }

  void _onTick(Duration elapsed) {
    // ~30 quadros por segundo bastam para movimentos lentos e poupam bateria.
    if (elapsed - _last < const Duration(milliseconds: 33)) return;
    _last = elapsed;
    _clock.value = elapsed.inMicroseconds / 1e6;
  }

  @override
  void didUpdateWidget(LivingLandscape old) {
    super.didUpdateWidget(old);
    _world.seedBlooms(widget.flowers, _clock.value);
    if (widget.celebrate && !old.celebrate) _world.requestFlock(_clock.value, big: true);
    final shouldRun = widget.animate && LandscapeDebug.frozenSeconds == null;
    if (shouldRun && !_ticker.isActive) _ticker.start();
    if (!shouldRun && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = LandscapeDebug.fixedTime ?? DateTime.now();
    return SizedBox(
      height: widget.height,
      child: Stack(fit: StackFit.expand, children: [
        ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _ScenePainter(
                clock: _clock,
                world: _world,
                now: now,
                palette: SkyPalette.at(now),
                ground: widget.groundColor,
                flowers: widget.flowers,
                animate: widget.animate,
                celebrate: widget.celebrate,
              ),
            ),
          ),
        ),
        if (widget.child != null) widget.child!,
      ]),
    );
  }
}

// ============================================================== simulação

class _Flock {
  final double start;
  final double y; // 0..1 da altura
  final double speed; // larguras por segundo
  final bool leftToRight;
  final List<Offset> offsets; // formação (px)
  final List<double> phases;
  final double size;
  _Flock(this.start, this.y, this.speed, this.leftToRight, this.offsets, this.phases, this.size);
}

class _World {
  final _rng = math.Random(7);
  final flocks = <_Flock>[];
  double nextFlock = 3.5;
  final blooms = <String, double>{}; // chave -> instante em que desabrochou
  final _states = <String, FlowerState>{};

  void seedBlooms(List<FlowerSpec> flowers, double t, {bool instant = false}) {
    for (final f in flowers) {
      final prev = _states[f.key];
      if (f.state == FlowerState.bloom && prev != FlowerState.bloom) {
        blooms[f.key] = instant || prev == null ? -10 : t;
      }
      _states[f.key] = f.state;
    }
  }

  void requestFlock(double t, {bool big = false}) => _spawn(t, big: big);

  void _spawn(double t, {bool big = false}) {
    final n = big ? 11 + _rng.nextInt(4) : 5 + _rng.nextInt(5);
    final ltr = _rng.nextDouble() > 0.3;
    final offsets = <Offset>[];
    final phases = <double>[];
    for (var i = 0; i < n; i++) {
      final row = (i + 1) ~/ 2;
      final side = i.isOdd ? -1.0 : 1.0;
      offsets.add(Offset(-row * (13 + _rng.nextDouble() * 5), side * row * (6 + _rng.nextDouble() * 3) + _rng.nextDouble() * 4));
      phases.add(_rng.nextDouble() * math.pi * 2);
    }
    flocks.add(_Flock(t, 0.14 + _rng.nextDouble() * 0.26, 1 / (13 + _rng.nextDouble() * 6), ltr, offsets, phases,
        big ? 7.5 : 5.5 + _rng.nextDouble() * 2));
  }

  void step(double t, bool night) {
    flocks.removeWhere((f) => (t - f.start) * f.speed > 1.6);
    // Nos prints (tempo congelado) mostra uma revoada já no meio do céu.
    if (LandscapeDebug.frozenSeconds != null) {
      if (flocks.isEmpty && !night) _spawn(t - 6);
      return;
    }
    if (t >= nextFlock) {
      if (!night) _spawn(t);
      nextFlock = t + 20 + _rng.nextDouble() * 22;
    }
  }
}

// ================================================================ desenho

class _ScenePainter extends CustomPainter {
  final ValueNotifier<double> clock;
  final _World world;
  final DateTime now;
  final SkyPalette palette;
  final Color ground;
  final List<FlowerSpec> flowers;
  final bool animate;
  final bool celebrate;

  _ScenePainter({
    required this.clock,
    required this.world,
    required this.now,
    required this.palette,
    required this.ground,
    required this.flowers,
    required this.animate,
    required this.celebrate,
  }) : super(repaint: clock);

  static final _stars = List.generate(70, (i) {
    final r = math.Random(i * 31 + 5);
    return (r.nextDouble(), r.nextDouble() * 0.62, 0.6 + r.nextDouble() * 1.3, r.nextDouble() * 6.28);
  });

  static final _fireflies = List.generate(12, (i) {
    final r = math.Random(i * 17 + 3);
    return (r.nextDouble(), 0.66 + r.nextDouble() * 0.2, r.nextDouble() * 6.28, 0.4 + r.nextDouble() * 0.6);
  });

  double _farY(double x, Size s) =>
      s.height * (0.58 + 0.045 * math.sin(x / s.width * 2 * math.pi * 1.25 + 0.6) + 0.025 * math.sin(x / s.width * 2 * math.pi * 3.1 + 1.7));

  double _midY(double x, Size s) =>
      s.height * (0.70 + 0.05 * math.sin(x / s.width * 2 * math.pi * 0.85 + 2.2) + 0.02 * math.sin(x / s.width * 2 * math.pi * 2.6 + 0.4));

  double _frontY(double x, Size s) =>
      s.height * (0.86 + 0.035 * math.sin(x / s.width * 2 * math.pi * 0.7 + 4.0) + 0.012 * math.sin(x / s.width * 2 * math.pi * 2.2));

  Path _hill(Size s, double Function(double, Size) f) {
    final p = Path()..moveTo(0, s.height);
    for (var x = 0.0; x <= s.width + 6; x += 6) {
      p.lineTo(x, f(x, s));
    }
    return p
      ..lineTo(s.width, s.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = LandscapeDebug.frozenSeconds ?? clock.value;
    final w = size.width, h = size.height;
    final pal = palette;
    world.step(t, pal.night > 0.5);

    // Céu.
    final sky = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [pal.top, pal.mid, pal.horizon],
          stops: const [0, 0.55, 0.8],
        ).createShader(sky),
    );

    // Estrelas.
    if (pal.night > 0.05) {
      final star = Paint()..color = Colors.white;
      for (final (sx, sy, r, ph) in _stars) {
        final tw = animate ? 0.55 + 0.45 * math.sin(t * 1.6 + ph) : 0.8;
        star.color = Colors.white.withValues(alpha: (pal.night * tw).clamp(0, 1));
        canvas.drawCircle(Offset(sx * w, sy * h), r, star);
      }
    }

    // Sol (dia) ou lua (noite) percorrendo o arco do céu.
    final (sr, ss) = sunTimes(now);
    final hour = now.hour + now.minute / 60 + now.second / 3600;
    // O arco fica à direita, para o sol e a lua não passarem por trás da
    // saudação (alinhada à esquerda).
    final horizonY = h * 0.66;
    final arcH = h * 0.47;
    double arcX(double p) => w * (0.32 + 0.62 * p);
    if (hour > sr - 0.4 && hour < ss + 0.4) {
      final p = ((hour - sr) / (ss - sr)).clamp(-0.05, 1.05);
      final c = Offset(arcX(p), horizonY - math.sin(p.clamp(0.0, 1.0) * math.pi) * arcH);
      final r = w * 0.065;
      canvas.drawCircle(
        c,
        r * 4.5,
        Paint()
          ..shader = RadialGradient(colors: [pal.glow, pal.glow.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r * 4.5)),
      );
      final sunColor = Color.lerp(const Color(0xFFFFF4CF), const Color(0xFFFFB25C), pal.warmth)!;
      canvas.drawCircle(c, r, Paint()..color = sunColor);
    } else {
      // Lua: do pôr ao próximo nascer do sol.
      final nightLen = 24 - (ss - sr);
      final since = hour >= ss ? hour - ss : hour + 24 - ss;
      final p = (since / nightLen).clamp(0.0, 1.0);
      final c = Offset(arcX(p), horizonY - math.sin(p * math.pi) * arcH * 0.9);
      final r = w * 0.045;
      canvas.drawCircle(
        c,
        r * 3.2,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0x40DCE6FF), const Color(0x00DCE6FF)])
              .createShader(Rect.fromCircle(center: c, radius: r * 3.2)),
      );
      final crescent = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
        Path()..addOval(Rect.fromCircle(center: c.translate(r * 0.48, -r * 0.28), radius: r * 0.9)),
      );
      canvas.drawPath(crescent, Paint()..color = const Color(0xFFF4F1E4));
    }

    // Nuvens.
    final cloudAlpha = (0.9 - pal.night * 0.8).clamp(0.08, 0.9);
    final cloudColor = Color.lerp(Colors.white, const Color(0xFFFFC7B5), pal.warmth * 0.7)!.withValues(alpha: cloudAlpha);
    final cloudPaint = Paint()
      ..color = cloudColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    for (var i = 0; i < 4; i++) {
      final speed = 5.0 + i * 2.3;
      final span = w + 160;
      final x = ((i * 0.31 * span) + (animate ? t * speed : 0)) % span - 80;
      final y = h * (0.12 + 0.09 * i % 0.32);
      final sc = 0.7 + (i % 3) * 0.22;
      for (final (dx, dy, r) in const [(0.0, 0.0, 16.0), (16.0, -6.0, 13.0), (30.0, 2.0, 12.0), (-14.0, 4.0, 11.0), (8.0, 6.0, 14.0)]) {
        canvas.drawCircle(Offset(x + dx * sc, y + dy * sc), r * sc, cloudPaint);
      }
    }

    // Pássaros.
    if (animate || LandscapeDebug.frozenSeconds != null) {
      final ink = Color.lerp(const Color(0xFF233038), const Color(0xFF0E1420), pal.warmth)!.withValues(alpha: 0.62);
      final bird = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round;
      for (final f in world.flocks) {
        final prog = (t - f.start) * f.speed;
        final baseX = f.leftToRight ? -0.25 * w + prog * w * 1.5 : w * 1.25 - prog * w * 1.5;
        final baseY = h * f.y + math.sin(prog * 5) * 6;
        for (var i = 0; i < f.offsets.length; i++) {
          final o = f.offsets[i];
          final x = baseX + (f.leftToRight ? o.dx : -o.dx);
          final y = baseY + o.dy;
          final flap = math.sin(t * 9 + f.phases[i]);
          final s = f.size;
          final wingY = y - s * 0.55 * flap;
          final path = Path()
            ..moveTo(x - s, wingY)
            ..quadraticBezierTo(x - s * 0.45, y - s * 0.35 - flap * s * 0.2, x, y)
            ..quadraticBezierTo(x + s * 0.45, y - s * 0.35 - flap * s * 0.2, x + s, wingY);
          canvas.drawPath(path, bird);
        }
      }
    }

    // Colinas: distante, intermediária (com árvores) e a da frente, que
    // se funde com o fundo da tela.
    canvas.drawPath(_hill(size, _farY), Paint()..color = pal.hillFar);
    final midPaint = Paint()..color = pal.hillMid;
    canvas.drawPath(_hill(size, _midY), midPaint);
    final treeColor = Color.lerp(pal.hillMid, Colors.black, 0.22)!;
    for (final tx in const [0.14, 0.19, 0.63, 0.69, 0.73]) {
      final x = tx * w;
      final y = _midY(x, size);
      final th = 9 + (tx * 37 % 5);
      canvas.drawRect(Rect.fromLTWH(x - 1, y - th, 2, th + 2), Paint()..color = treeColor);
      canvas.drawCircle(Offset(x, y - th - 5), 7 + (tx * 53 % 3), Paint()..color = treeColor);
    }

    // Vaga-lumes à noite.
    if (pal.night > 0.3) {
      for (final (fx, fy, ph, sp) in _fireflies) {
        final dx = animate ? math.sin(t * sp + ph) * 10 : 0.0;
        final dy = animate ? math.cos(t * sp * 0.8 + ph) * 6 : 0.0;
        final glow = animate ? (0.5 + 0.5 * math.sin(t * 2.2 + ph)) : 0.7;
        final c = Offset(fx * w + dx, fy * h + dy);
        canvas.drawCircle(
          c,
          6,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFFE9FF8A).withValues(alpha: 0.55 * glow * pal.night),
              const Color(0x00E9FF8A),
            ]).createShader(Rect.fromCircle(center: c, radius: 6)),
        );
        canvas.drawCircle(c, 1.4, Paint()..color = const Color(0xFFF4FFB0).withValues(alpha: glow * pal.night));
      }
    }

    canvas.drawPath(_hill(size, _frontY), Paint()..color = ground);

    // Jardim do dia: uma flor por dose, da manhã (esquerda) à noite (direita).
    if (flowers.isNotEmpty) {
      final n = flowers.length;
      final margin = w * 0.08;
      final gap = n == 1 ? 0.0 : (w - margin * 2) / (n - 1);
      for (var i = 0; i < n; i++) {
        final f = flowers[i];
        final x = n == 1 ? w / 2 : margin + gap * i;
        final baseY = _frontY(x, size) + 3;
        final sway = animate ? math.sin(t * 1.3 + i * 0.9) * 1.8 : 0.0;
        _drawFlower(canvas, f, Offset(x, baseY), sway, t, i);
      }
    }
  }

  void _drawFlower(Canvas canvas, FlowerSpec f, Offset base, double sway, double t, int i) {
    final stemH = 22.0 + (i % 3) * 3;
    final color = Color(f.color);
    final stem = Paint()
      ..color = const Color(0xFF3E8F6A)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final droop = f.state == FlowerState.missed ? 7.0 : 0.0;
    final top = Offset(base.dx + sway + droop, base.dy - stemH + droop * 0.6);
    final stemPath = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(base.dx + sway * 0.3, base.dy - stemH * 0.5, top.dx, top.dy);
    canvas.drawPath(stemPath, stem);
    // Folhinha.
    final leaf = Path()
      ..moveTo(base.dx + sway * 0.2, base.dy - stemH * 0.35)
      ..quadraticBezierTo(base.dx + 8 + sway * 0.2, base.dy - stemH * 0.55, base.dx + 9 + sway * 0.3, base.dy - stemH * 0.3)
      ..quadraticBezierTo(base.dx + 4, base.dy - stemH * 0.25, base.dx + sway * 0.2, base.dy - stemH * 0.35);
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF4FA77D));

    switch (f.state) {
      case FlowerState.bud:
        canvas.drawOval(Rect.fromCenter(center: top, width: 8, height: 11), Paint()..color = Color.lerp(color, const Color(0xFF4FA77D), 0.45)!);
      case FlowerState.missed:
        canvas.drawOval(Rect.fromCenter(center: top, width: 7, height: 9), Paint()..color = const Color(0xFFA7AFAB));
      case FlowerState.bloom:
        final since = t - (world.blooms[f.key] ?? -10);
        final grow = since < 0 ? 1.0 : Curves.elasticOut.transform((since / 1.1).clamp(0.0, 1.0));
        final r = 6.5 * grow;
        // Halo claro para a flor se destacar sobre a colina.
        canvas.drawCircle(top, r * 2.1, Paint()..color = Colors.white.withValues(alpha: 0.35 * grow));
        final petal = Paint()..color = Color.lerp(color, Colors.white, 0.12)!;
        final spin = animate ? t * 0.15 + i : i.toDouble();
        for (var k = 0; k < 5; k++) {
          final a = spin + k * 2 * math.pi / 5;
          canvas.drawCircle(top + Offset(math.cos(a), math.sin(a)) * r, r * 0.78, petal);
        }
        canvas.drawCircle(top, r * 0.62, Paint()..color = const Color(0xFFFFE08A));
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.palette != palette || old.flowers != flowers || old.ground != ground || old.now != now || old.animate != animate;
}

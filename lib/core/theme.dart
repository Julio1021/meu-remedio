import 'package:flutter/material.dart';

import '../domain/schedule_engine.dart';

/// Família tipográfica do app (Plus Jakarta Sans, embutida em assets/fonts).
const appFont = 'Jakarta';

/// Serifada dos textos de leitura (Lora, embutida em assets/fonts_serif).
const readingFont = 'Lora';

/// Paleta "Jade": verde-jade profundo, fundo sálvia quase branco, tinta
/// escura de alto contraste e cores de estado bem distintas entre si.
class AppColors {
  static const primary = Color(0xFF0E7C66);
  static const primaryDark = Color(0xFF07493D);
  static const accent = Color(0xFF14A383);
  static const coral = Color(0xFFF06A4D);
  static const info = Color(0xFF3B78E7);
  static const success = Color(0xFF16A06A);
  static const pending = Color(0xFFE48A06);
  static const danger = Color(0xFFDA4545);
  static const neutral = Color(0xFF86938C);
  static const lightBg = Color(0xFFF3F6F4);
  static const darkBg = Color(0xFF0C1210);
  static const darkSurface = Color(0xFF151D1A);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF07493D), Color(0xFF0E7C66), Color(0xFF16977B)],
  );

  static const alarmGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF052E27), Color(0xFF07493D), Color(0xFF0E7C66)],
  );

  static const medPalette = <int>[
    0xFF0E7C66,
    0xFF3B78E7,
    0xFF7C5CD6,
    0xFFE2553F,
    0xFFE09A00,
    0xFF16A06A,
    0xFFD9488B,
    0xFF4F5F66,
  ];

  static Color forStatus(DoseStatus s) => switch (s) {
        DoseStatus.taken => success,
        DoseStatus.pending => neutral,
        DoseStatus.next => primary,
        DoseStatus.snoozed => pending,
        DoseStatus.late => pending,
        DoseStatus.missed => danger,
        DoseStatus.skipped => danger,
        DoseStatus.cancelled => neutral,
      };

  static IconData iconForStatus(DoseStatus s) => switch (s) {
        DoseStatus.taken => Icons.check_circle_rounded,
        DoseStatus.pending => Icons.schedule_rounded,
        DoseStatus.next => Icons.notifications_active_rounded,
        DoseStatus.snoozed => Icons.snooze_rounded,
        DoseStatus.late => Icons.error_rounded,
        DoseStatus.missed => Icons.help_rounded,
        DoseStatus.skipped => Icons.do_not_disturb_on_rounded,
        DoseStatus.cancelled => Icons.block_rounded,
      };
}

/// Tons auxiliares do tema (lidos com `context.tones`).
@immutable
class Tones extends ThemeExtension<Tones> {
  final Color surface2; // fundo de campos, trilhos e blocos internos
  final Color ink2; // texto secundário
  final Color ink3; // texto terciário / desabilitado
  final Color line; // divisórias e bordas
  final Color primarySoft; // fundo suave da cor principal
  final Color shadow;

  const Tones({
    required this.surface2,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.primarySoft,
    required this.shadow,
  });

  static const light = Tones(
    surface2: Color(0xFFEAF0EC),
    ink2: Color(0xFF4E5D56),
    ink3: Color(0xFF86938C),
    line: Color(0xFFDDE5E0),
    primarySoft: Color(0xFFDDF2EA),
    shadow: Color(0x1A07493D),
  );

  static const dark = Tones(
    surface2: Color(0xFF1D2824),
    ink2: Color(0xFFA9B8B1),
    ink3: Color(0xFF74827B),
    line: Color(0xFF27332E),
    primarySoft: Color(0xFF123A31),
    shadow: Color(0x00000000),
  );

  @override
  Tones copyWith({Color? surface2, Color? ink2, Color? ink3, Color? line, Color? primarySoft, Color? shadow}) => Tones(
        surface2: surface2 ?? this.surface2,
        ink2: ink2 ?? this.ink2,
        ink3: ink3 ?? this.ink3,
        line: line ?? this.line,
        primarySoft: primarySoft ?? this.primarySoft,
        shadow: shadow ?? this.shadow,
      );

  @override
  Tones lerp(ThemeExtension<Tones>? other, double t) {
    if (other is! Tones) return this;
    return Tones(
      surface2: Color.lerp(surface2, other.surface2, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      ink3: Color.lerp(ink3, other.ink3, t)!,
      line: Color.lerp(line, other.line, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}

extension ThemeX on BuildContext {
  Tones get tones => Theme.of(this).extension<Tones>() ?? Tones.light;
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

IconData iconForForm(String form) => switch (form) {
      'Comprimido' => Icons.medication_rounded,
      'Cápsula' => Icons.medication_liquid_rounded,
      'Gotas' => Icons.water_drop_rounded,
      'Solução' || 'Xarope' => Icons.local_drink_rounded,
      'Pomada' => Icons.healing_rounded,
      'Spray' || 'Inalador' => Icons.air_rounded,
      'Injetável' => Icons.vaccines_rounded,
      'Adesivo' => Icons.crop_square_rounded,
      _ => Icons.medical_services_rounded,
    };

ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final tones = light ? Tones.light : Tones.dark;
  final ink = light ? const Color(0xFF13201B) : const Color(0xFFE8F0EC);
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
    primary: light ? AppColors.primary : const Color(0xFF45C9A8),
    onPrimary: light ? Colors.white : const Color(0xFF00241D),
    secondary: AppColors.coral,
    onSecondary: Colors.white,
    tertiary: AppColors.info,
    error: AppColors.danger,
    surface: light ? Colors.white : AppColors.darkSurface,
    onSurface: ink,
    onSurfaceVariant: tones.ink2,
    outline: tones.ink3,
    outlineVariant: tones.line,
    surfaceContainerHighest: tones.surface2,
    surfaceContainerHigh: tones.surface2,
    surfaceContainer: light ? const Color(0xFFF0F4F1) : const Color(0xFF18211D),
    surfaceContainerLow: light ? Colors.white : AppColors.darkSurface,
    primaryContainer: tones.primarySoft,
    onPrimaryContainer: light ? AppColors.primaryDark : const Color(0xFFB6F0DF),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness, fontFamily: appFont);
  TextStyle? w(TextStyle? s, FontWeight weight, {double? size, double? height, double? spacing}) =>
      s?.copyWith(fontWeight: weight, fontSize: size, height: height, letterSpacing: spacing, color: ink);
  final text = base.textTheme.copyWith(
    displaySmall: w(base.textTheme.displaySmall, FontWeight.w800, spacing: -1),
    headlineLarge: w(base.textTheme.headlineLarge, FontWeight.w800, size: 30, spacing: -0.8, height: 1.15),
    headlineMedium: w(base.textTheme.headlineMedium, FontWeight.w800, size: 26, spacing: -0.6, height: 1.15),
    headlineSmall: w(base.textTheme.headlineSmall, FontWeight.w800, size: 22, spacing: -0.4, height: 1.2),
    titleLarge: w(base.textTheme.titleLarge, FontWeight.w800, size: 20, spacing: -0.3),
    titleMedium: w(base.textTheme.titleMedium, FontWeight.w700, size: 16.5, spacing: -0.1),
    titleSmall: w(base.textTheme.titleSmall, FontWeight.w700, size: 14.5),
    bodyLarge: w(base.textTheme.bodyLarge, FontWeight.w500, size: 16, height: 1.4),
    bodyMedium: w(base.textTheme.bodyMedium, FontWeight.w500, size: 14.5, height: 1.4),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500, fontSize: 12.5, color: tones.ink2),
    labelLarge: w(base.textTheme.labelLarge, FontWeight.w700, size: 15),
    labelMedium: w(base.textTheme.labelMedium, FontWeight.w700, size: 12.5),
    labelSmall: base.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.1, color: tones.ink2),
  );
  final radius16 = BorderRadius.circular(16);

  return base.copyWith(
    textTheme: text,
    extensions: [tones],
    scaffoldBackgroundColor: light ? AppColors.lightBg : AppColors.darkBg,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: light ? AppColors.lightBg : AppColors.darkBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: text.titleLarge,
      foregroundColor: ink,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: tones.line)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: RoundedRectangleBorder(borderRadius: radius16),
        textStyle: text.labelLarge?.copyWith(fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        foregroundColor: scheme.primary,
        side: BorderSide(color: tones.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: radius16),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: text.labelLarge, minimumSize: const Size(48, 44)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      highlightElevation: 4,
      extendedTextStyle: text.labelLarge?.copyWith(fontSize: 15.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      labelStyle: TextStyle(color: tones.ink2, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: tones.ink3, fontWeight: FontWeight.w500),
      border: OutlineInputBorder(borderRadius: radius16, borderSide: BorderSide(color: tones.line, width: 1.5)),
      enabledBorder: OutlineInputBorder(borderRadius: radius16, borderSide: BorderSide(color: tones.line, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: radius16, borderSide: BorderSide(color: scheme.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      selectedColor: scheme.primary,
      checkmarkColor: scheme.onPrimary,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: appFont,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: WidgetStateColor.resolveWith((st) => st.contains(WidgetState.selected) ? scheme.onPrimary : ink),
      ),
      side: WidgetStateBorderSide.resolveWith(
          (st) => BorderSide(color: st.contains(WidgetState.selected) ? scheme.primary : tones.line, width: 1.5)),
      backgroundColor: scheme.surface,
      iconTheme: IconThemeData(color: scheme.primary, size: 18),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.primary : scheme.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.onPrimary : ink),
        side: WidgetStatePropertyAll(BorderSide(color: tones.line, width: 1.5)),
        textStyle: WidgetStatePropertyAll(text.labelLarge?.copyWith(fontSize: 14)),
        minimumSize: const WidgetStatePropertyAll(Size(48, 46)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : tones.ink3),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.primary : tones.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.primary : tones.line),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tones.primarySoft,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 26, color: s.contains(WidgetState.selected) ? scheme.primary : tones.ink3)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: appFont,
            fontSize: 12.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color: s.contains(WidgetState.selected) ? scheme.primary : tones.ink2,
          )),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.primary,
      unselectedLabelColor: tones.ink2,
      indicatorColor: scheme.primary,
      dividerColor: tones.line,
      labelStyle: text.titleSmall,
      unselectedLabelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      iconColor: scheme.primary,
    ),
    dividerTheme: DividerThemeData(color: tones.line, space: 1, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium?.copyWith(color: tones.ink2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: light ? const Color(0xFF13201B) : const Color(0xFF2A3833),
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
      actionTextColor: const Color(0xFF7FE3C8),
      shape: RoundedRectangleBorder(borderRadius: radius16),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: tones.surface2),
    sliderTheme: SliderThemeData(activeTrackColor: scheme.primary, thumbColor: scheme.primary, inactiveTrackColor: tones.surface2),
  );
}

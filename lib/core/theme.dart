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

  // ---- Tema claro "Vidro Lima": vidro branco, tinta preta e verde-limão.
  static const ink = Color(0xFF14160F); // preto quente (botões, textos fortes)
  static const lime = Color(0xFFC4F23A); // verde-limão vivo (sobre preto)
  static const limeGlow = Color(0xFFDDF98E); // limão claro dos degradês
  static const limeSoft = Color(0xFFEEF8D3); // fundo suave de destaque
  static const limeInk = Color(0xFF4F7300); // limão escuro legível sobre branco
  static const glassBg = Color(0xFFECEDE9); // fundo cinza-pérola das telas
  static const limeNeon = Color(0xFFC6FF3D); // limão fluorescente sólido (destaques, texto preto)

  // Fundo da tela Hoje: pérola em cima (mesma cor da colina da frente) que
  // desce para limão. O fim é igual atrás da barra de baixo, sem emenda.
  static const homeTop = Color(0xFFF0F1EC);
  static const homeBottom = Color(0xFFD5F57E);
  static const homeGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [homeTop, homeTop, Color(0xFFEDF2E0), Color(0xFFE2F3B4), homeBottom],
    stops: [0, 0.36, 0.58, 0.8, 1],
  );

  /// Degradê do cartão principal (branco que vira limão no canto).
  static const limeHero = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFBFCF8), Color(0xFFF5F9EA), Color(0xFFDDF98E)],
    stops: [0, 0.55, 1],
  );

  /// Cartão escuro de leitura no tema claro (preto com reflexo oliva).
  static const inkHero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF14160F), Color(0xFF1E2214), Color(0xFF334014)],
  );

  /// Mesmo cartão quando a dose está atrasada (branco que vira âmbar).
  static const amberHero = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFCFBF8), Color(0xFFFBF4E6), Color(0xFFFFD99A)],
    stops: [0, 0.55, 1],
  );

  /// Mesmo cartão para alertas (branco que vira coral).
  static const coralHero = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFCFAF9), Color(0xFFFBEFEB), Color(0xFFFFC7B8)],
    stops: [0, 0.55, 1],
  );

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
    surface2: Color(0xFFF0F1ED),
    ink2: Color(0xFF575C53),
    ink3: Color(0xFF8D9188),
    line: Color(0xFFE3E5DF),
    primarySoft: AppColors.limeSoft,
    shadow: Color(0x14141A0A),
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
  // O tema claro tem visual próprio ("Vidro Lima"); o escuro segue como era.
  if (brightness == Brightness.light) return _buildGlassLight();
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


// ===================================================== tema claro "Vidro Lima"

/// Tema claro: fundo cinza-pérola, cartões de vidro branco, tinta preta e
/// destaques em verde-limão (botões pretos com texto limão).
ThemeData _buildGlassLight() {
  const tones = Tones.light;
  const ink = AppColors.ink;
  const lime = AppColors.lime;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF7FA80F),
    brightness: Brightness.light,
    primary: ink,
    onPrimary: lime,
    secondary: AppColors.coral,
    onSecondary: Colors.white,
    tertiary: AppColors.info,
    error: AppColors.danger,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: tones.ink2,
    outline: tones.ink3,
    outlineVariant: tones.line,
    surfaceContainerHighest: tones.surface2,
    surfaceContainerHigh: tones.surface2,
    surfaceContainer: const Color(0xFFF5F6F2),
    surfaceContainerLow: Colors.white,
    surfaceContainerLowest: Colors.white,
    primaryContainer: AppColors.limeSoft,
    onPrimaryContainer: const Color(0xFF2C3A05),
    secondaryContainer: AppColors.limeSoft,
    onSecondaryContainer: const Color(0xFF2C3A05),
    inversePrimary: lime,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.light, fontFamily: appFont);
  TextStyle? w(TextStyle? s, FontWeight weight, {double? size, double? height, double? spacing}) =>
      s?.copyWith(fontWeight: weight, fontSize: size, height: height, letterSpacing: spacing, color: ink);
  final text = base.textTheme.copyWith(
    displaySmall: w(base.textTheme.displaySmall, FontWeight.w800, spacing: -1.2),
    headlineLarge: w(base.textTheme.headlineLarge, FontWeight.w800, size: 31, spacing: -1, height: 1.12),
    headlineMedium: w(base.textTheme.headlineMedium, FontWeight.w800, size: 28, spacing: -0.9, height: 1.12),
    headlineSmall: w(base.textTheme.headlineSmall, FontWeight.w800, size: 22, spacing: -0.5, height: 1.2),
    titleLarge: w(base.textTheme.titleLarge, FontWeight.w800, size: 20, spacing: -0.4),
    titleMedium: w(base.textTheme.titleMedium, FontWeight.w700, size: 16.5, spacing: -0.2),
    titleSmall: w(base.textTheme.titleSmall, FontWeight.w700, size: 14.5, spacing: -0.1),
    bodyLarge: w(base.textTheme.bodyLarge, FontWeight.w500, size: 16, height: 1.4),
    bodyMedium: w(base.textTheme.bodyMedium, FontWeight.w500, size: 14.5, height: 1.4),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500, fontSize: 12.5, color: tones.ink2),
    labelLarge: w(base.textTheme.labelLarge, FontWeight.w700, size: 15),
    labelMedium: w(base.textTheme.labelMedium, FontWeight.w700, size: 12.5),
    labelSmall: base.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.5, color: tones.ink2),
  );
  const pill = StadiumBorder();
  final radius18 = BorderRadius.circular(18);
  final selected = WidgetState.selected;

  return base.copyWith(
    textTheme: text,
    extensions: const [tones],
    scaffoldBackgroundColor: AppColors.glassBg,
    canvasColor: AppColors.glassBg,
    splashFactory: InkSparkle.splashFactory,
    highlightColor: ink.withValues(alpha: 0.04),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.glassBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 21),
      foregroundColor: ink,
      iconTheme: const IconThemeData(color: ink),
    ),
    iconTheme: const IconThemeData(color: ink),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white.withValues(alpha: 0.86),
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: const BorderSide(color: Colors.white)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: lime,
        disabledBackgroundColor: tones.line,
        disabledForegroundColor: tones.ink3,
        minimumSize: const Size(64, 54),
        shape: pill,
        textStyle: text.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        elevation: 0,
        shadowColor: tones.shadow,
        minimumSize: const Size(64, 54),
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        foregroundColor: ink,
        backgroundColor: Colors.white.withValues(alpha: 0.7),
        side: BorderSide(color: tones.line, width: 1.5),
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ink, textStyle: text.labelLarge, minimumSize: const Size(48, 44), shape: pill),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: ink,
      foregroundColor: lime,
      elevation: 3,
      highlightElevation: 5,
      extendedTextStyle: text.labelLarge?.copyWith(fontSize: 15.5, fontWeight: FontWeight.w800),
      shape: pill,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.9),
      labelStyle: TextStyle(color: tones.ink2, fontWeight: FontWeight.w600),
      floatingLabelStyle: const TextStyle(color: ink, fontWeight: FontWeight.w700),
      hintStyle: TextStyle(color: tones.ink3, fontWeight: FontWeight.w500),
      prefixIconColor: tones.ink2,
      suffixIconColor: tones.ink2,
      border: OutlineInputBorder(borderRadius: radius18, borderSide: BorderSide(color: tones.line, width: 1.5)),
      enabledBorder: OutlineInputBorder(borderRadius: radius18, borderSide: BorderSide(color: tones.line, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: radius18, borderSide: const BorderSide(color: ink, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: ink,
      selectionColor: AppColors.lime.withValues(alpha: 0.55),
      selectionHandleColor: ink,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: pill,
      selectedColor: ink,
      checkmarkColor: lime,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: appFont,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: WidgetStateColor.resolveWith((st) => st.contains(selected) ? lime : ink),
      ),
      side: WidgetStateBorderSide.resolveWith(
          (st) => BorderSide(color: st.contains(selected) ? ink : tones.line, width: 1.5)),
      backgroundColor: Colors.white.withValues(alpha: 0.85),
      iconTheme: const IconThemeData(color: ink, size: 18),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? ink : Colors.white.withValues(alpha: 0.85)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? lime : ink),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? lime : ink),
        side: WidgetStatePropertyAll(BorderSide(color: tones.line, width: 1.5)),
        textStyle: WidgetStatePropertyAll(text.labelLarge?.copyWith(fontSize: 14)),
        minimumSize: const WidgetStatePropertyAll(Size(48, 46)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? lime : Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? ink : const Color(0xFFDCDED7)),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? ink : const Color(0xFFDCDED7)),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? ink : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(lime),
      side: BorderSide(color: tones.ink3, width: 1.8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(selected) ? ink : tones.ink3)),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.white,
      indicatorShape: pill,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 25, color: s.contains(selected) ? ink : tones.ink2)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: appFont,
            fontSize: 12.5,
            fontWeight: s.contains(selected) ? FontWeight.w800 : FontWeight.w600,
            color: s.contains(selected) ? ink : tones.ink2,
          )),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: lime,
      unselectedLabelColor: tones.ink2,
      indicator: const ShapeDecoration(shape: StadiumBorder(), color: ink),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      splashBorderRadius: BorderRadius.circular(40),
      labelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
      unselectedLabelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      iconColor: ink,
      shape: RoundedRectangleBorder(borderRadius: radius18),
    ),
    dividerTheme: DividerThemeData(color: tones.line, space: 1, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: const Color(0xFFF8F9F6),
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: const Color(0xFFCDD0C8),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFFFBFBF9),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium?.copyWith(color: tones.ink2),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: const Color(0xFFFBFBF9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      dialBackgroundColor: tones.surface2,
      dialHandColor: ink,
      dialTextColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? lime : ink),
      hourMinuteColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? AppColors.limeSoft : tones.surface2),
      hourMinuteTextColor: ink,
      dayPeriodColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? ink : Colors.transparent),
      dayPeriodTextColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? lime : ink),
      entryModeIconColor: ink,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: const Color(0xFFFBFBF9),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      headerBackgroundColor: AppColors.limeSoft,
      headerForegroundColor: ink,
      todayBorder: const BorderSide(color: ink, width: 1.5),
      dayBackgroundColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? ink : Colors.transparent),
      dayForegroundColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? lime : ink),
      yearBackgroundColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? ink : Colors.transparent),
      yearForegroundColor: WidgetStateColor.resolveWith((s) => s.contains(selected) ? lime : ink),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xFFFBFBF9),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius18),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
      actionTextColor: lime,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontFamily: appFont, color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
    ),
    badgeTheme: const BadgeThemeData(backgroundColor: AppColors.coral),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: ink, linearTrackColor: tones.line, circularTrackColor: tones.line),
    sliderTheme: SliderThemeData(
      activeTrackColor: ink,
      thumbColor: ink,
      inactiveTrackColor: const Color(0xFFDCDED7),
      overlayColor: AppColors.lime.withValues(alpha: 0.3),
      valueIndicatorColor: ink,
      valueIndicatorTextStyle: const TextStyle(fontFamily: appFont, color: lime, fontWeight: FontWeight.w800),
    ),
  );
}

/// Decoração do "vidro branco" do tema claro: branco translúcido com brilho
/// no alto, borda branca e sombra longa e suave.
BoxDecoration glassDecoration({double radius = 26, Color? tint, Color? border, Gradient? gradient, bool shadow = true}) => BoxDecoration(
      // Cores opacas: a sombra não pode aparecer "através" do cartão.
      color: gradient == null && tint != null ? Color.alphaBlend(tint, Colors.white) : null,
      gradient: gradient ??
          (tint != null
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFFFFF), Color(0xFFF8F9F5)],
                )),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border ?? Colors.white, width: 1.2),
      boxShadow: shadow
          ? const [
              BoxShadow(color: Color(0x12141A0A), blurRadius: 28, offset: Offset(0, 10), spreadRadius: -6),
              BoxShadow(color: Color(0x0A141A0A), blurRadius: 4, offset: Offset(0, 1)),
            ]
          : null,
    );

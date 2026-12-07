import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 一套语义色板，深色/浅色各一份，挂在 ThemeData 上。
/// 用 `context.c.xxx` 取色，这样切换主题时所有依赖它的组件都会重建。
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color bg;
  final Color bgLift;
  final Color surface;
  final Color surfaceHigh;
  final Color line;
  final Color lineSoft;
  final Color ink;
  final Color muted;
  final Color faint;
  final Color red;
  final Color redSoft;
  final Color blue;
  final Color blueSoft;
  final Color gold;
  final Color mint;
  final bool dark;

  const Palette({
    required this.bg,
    required this.bgLift,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.lineSoft,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.red,
    required this.redSoft,
    required this.blue,
    required this.blueSoft,
    required this.gold,
    required this.mint,
    required this.dark,
  });

  static const darkPalette = Palette(
    bg: Color(0xFF0A0D13),
    bgLift: Color(0xFF0E131C),
    surface: Color(0xFF141A25),
    surfaceHigh: Color(0xFF1A2130),
    line: Color(0xFF273042),
    lineSoft: Color(0xFF1E2635),
    ink: Color(0xFFEEF2F9),
    muted: Color(0xFF8B97AB),
    faint: Color(0xFF5C6678),
    red: Color(0xFFE44E33),
    redSoft: Color(0xFFF07A5C),
    blue: Color(0xFF3D7EE6),
    blueSoft: Color(0xFF6FA6F5),
    gold: Color(0xFFF2B543),
    mint: Color(0xFF46C9A0),
    dark: true,
  );

  static const lightPalette = Palette(
    bg: Color(0xFFF5F2EC),
    bgLift: Color(0xFFFFFDF9),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFF0EAE0),
    line: Color(0xFFDED5C8),
    lineSoft: Color(0xFFEBE4D9),
    ink: Color(0xFF1B1E24),
    muted: Color(0xFF6E6A62),
    faint: Color(0xFF9A948A),
    red: Color(0xFFD33F26),
    redSoft: Color(0xFFE2603F),
    blue: Color(0xFF2563C9),
    blueSoft: Color(0xFF3B76D9),
    gold: Color(0xFFA97514),
    mint: Color(0xFF15806A),
    dark: false,
  );

  static Palette of(Brightness b) => b == Brightness.dark ? darkPalette : lightPalette;

  @override
  Palette copyWith({
    Color? bg,
    Color? bgLift,
    Color? surface,
    Color? surfaceHigh,
    Color? line,
    Color? lineSoft,
    Color? ink,
    Color? muted,
    Color? faint,
    Color? red,
    Color? redSoft,
    Color? blue,
    Color? blueSoft,
    Color? gold,
    Color? mint,
    bool? dark,
  }) =>
      Palette(
        bg: bg ?? this.bg,
        bgLift: bgLift ?? this.bgLift,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        line: line ?? this.line,
        lineSoft: lineSoft ?? this.lineSoft,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        faint: faint ?? this.faint,
        red: red ?? this.red,
        redSoft: redSoft ?? this.redSoft,
        blue: blue ?? this.blue,
        blueSoft: blueSoft ?? this.blueSoft,
        gold: gold ?? this.gold,
        mint: mint ?? this.mint,
        dark: dark ?? this.dark,
      );

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: mix(bg, other.bg),
      bgLift: mix(bgLift, other.bgLift),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      line: mix(line, other.line),
      lineSoft: mix(lineSoft, other.lineSoft),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      faint: mix(faint, other.faint),
      red: mix(red, other.red),
      redSoft: mix(redSoft, other.redSoft),
      blue: mix(blue, other.blue),
      blueSoft: mix(blueSoft, other.blueSoft),
      gold: mix(gold, other.gold),
      mint: mix(mint, other.mint),
      dark: t < 0.5 ? dark : other.dark,
    );
  }
}

extension PaletteContext on BuildContext {
  Palette get c => Theme.of(this).extension<Palette>() ?? Palette.darkPalette;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

const tabular = [FontFeature.tabularFigures()];

TextStyle money(double size, {Color? color, FontWeight weight = FontWeight.w800, double spacing = -0.5}) =>
    TextStyle(
      fontSize: size,
      height: 1.05,
      color: color,
      fontWeight: weight,
      letterSpacing: spacing,
      fontFeatures: tabular,
    );

TextStyle label([double size = 11, Color? color]) => TextStyle(
      fontSize: size,
      height: 1.2,
      color: color,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.4,
    );

ThemeData buildTheme(Brightness brightness) {
  final c = Palette.of(brightness);
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  // 注意：copyWith 会整体替换子样式（丢掉颜色），所以 apply 必须放在最后
  final text = base.textTheme.copyWith(
        displayLarge: money(46),
        displayMedium: money(36),
        headlineMedium: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
        headlineSmall: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleLarge: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        titleMedium: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        bodyLarge: const TextStyle(fontSize: 15, height: 1.45),
        bodyMedium: const TextStyle(fontSize: 13.5, height: 1.45),
        bodySmall: TextStyle(fontSize: 12, color: c.muted, height: 1.3),
        labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.2),
      ).apply(bodyColor: c.ink, displayColor: c.ink);

  final overlay = brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

  return base.copyWith(
    extensions: [c],
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    textTheme: text,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.red,
      onPrimary: Colors.white,
      secondary: c.blue,
      onSecondary: Colors.white,
      surface: c.surface,
      onSurface: c.ink,
      error: c.red,
      onError: Colors.white,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: overlay,
      iconTheme: IconThemeData(color: c.ink),
    ),
    dividerTheme: DividerThemeData(color: c.lineSoft, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.dark ? c.surfaceHigh : c.ink,
      contentTextStyle: TextStyle(color: c.dark ? c.ink : c.bgLift, fontSize: 13.5),
      actionTextColor: c.gold,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.bgLift,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.bgLift,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.faint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c.red, width: 1.4),
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.red),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bgLift,
      indicatorColor: c.red.withValues(alpha: 0.16),
      height: 66,
      elevation: 0,
      labelTextStyle: WidgetStatePropertyAll(label(11.5, c.muted)),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected) ? c.redSoft : c.faint,
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';

/// Horizon design tokens (Penpot `Screens`) that have no exact Material role.
/// Read with `DreamPalette.of(context)`.
@immutable
class DreamPalette extends ThemeExtension<DreamPalette> {
  final Color canvas;
  final Color card;
  final Color adCard;
  final Color ink;
  final Color mutedInk;

  /// Lake for text and icons; [lakeFill] for filled buttons and the FAB.
  final Color lake;
  final Color lakeFill;
  final Color dawn;
  final Color mist;
  final Color danger;

  const DreamPalette({
    required this.canvas,
    required this.card,
    required this.adCard,
    required this.ink,
    required this.mutedInk,
    required this.lake,
    required this.lakeFill,
    required this.dawn,
    required this.mist,
    required this.danger,
  });

  static const light = DreamPalette(
    canvas: Color(0xFFE9EEF6),
    card: Color(0xFFFFFFFF),
    adCard: Color(0xFFDCE3EE),
    ink: Color(0xFF1F2350),
    mutedInk: Color(0xFF5A6085),
    lake: Color(0xFF2F7D86),
    lakeFill: Color(0xFF2F7D86),
    dawn: Color(0xFFF2A65A),
    mist: Color(0xFFB9C3D6),
    danger: Color(0xFFB4443A),
  );

  static const dark = DreamPalette(
    canvas: Color(0xFF151933),
    card: Color(0xFF1E2345),
    adCard: Color(0xFF1E2345),
    ink: Color(0xFFE6EAF5),
    mutedInk: Color(0xFF9AA3C4),
    lake: Color(0xFF6FC3CC),
    lakeFill: Color(0xFF2F7D86),
    dawn: Color(0xFFF2A65A),
    mist: Color(0xFF3A4170),
    danger: Color(0xFFE07066),
  );

  static DreamPalette of(BuildContext context) =>
      Theme.of(context).extension<DreamPalette>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  DreamPalette copyWith({
    Color? canvas,
    Color? card,
    Color? adCard,
    Color? ink,
    Color? mutedInk,
    Color? lake,
    Color? lakeFill,
    Color? dawn,
    Color? mist,
    Color? danger,
  }) => DreamPalette(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    adCard: adCard ?? this.adCard,
    ink: ink ?? this.ink,
    mutedInk: mutedInk ?? this.mutedInk,
    lake: lake ?? this.lake,
    lakeFill: lakeFill ?? this.lakeFill,
    dawn: dawn ?? this.dawn,
    mist: mist ?? this.mist,
    danger: danger ?? this.danger,
  );

  @override
  DreamPalette lerp(DreamPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return DreamPalette(
      canvas: mix(canvas, other.canvas),
      card: mix(card, other.card),
      adCard: mix(adCard, other.adCard),
      ink: mix(ink, other.ink),
      mutedInk: mix(mutedInk, other.mutedInk),
      lake: mix(lake, other.lake),
      lakeFill: mix(lakeFill, other.lakeFill),
      dawn: mix(dawn, other.dawn),
      mist: mix(mist, other.mist),
      danger: mix(danger, other.danger),
    );
  }
}

class AppTheme {
  static const String fontFamily = 'BricolageGrotesque';

  // Radii from the Penpot tokens.
  static const double inputRadius = 14;
  static const double buttonRadius = 16;
  static const double cardRadius = 20;
  static const double sheetRadius = 28;

  static final ThemeData lightTheme = _build(DreamPalette.light);
  static final ThemeData darkTheme = _build(DreamPalette.dark);

  static ThemeData _build(DreamPalette p) {
    final dark = p == DreamPalette.dark;
    final brightness = dark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: p.lakeFill,
      brightness: brightness,
    ).copyWith(
      primary: p.lake,
      onPrimary: dark ? p.canvas : Colors.white,
      secondary: p.dawn,
      onSecondary: const Color(0xFF1F2350),
      surface: p.canvas,
      onSurface: p.ink,
      onSurfaceVariant: p.mutedInk,
      surfaceContainerLowest: p.card,
      surfaceContainerLow: p.card,
      surfaceContainer: p.card,
      surfaceContainerHigh: p.adCard,
      surfaceContainerHighest: p.adCard,
      outline: p.mist,
      outlineVariant: p.mist,
      error: p.danger,
      onError: Colors.white,
    );

    final base = Typography.material2021(platform: TargetPlatform.android);
    final text = (dark ? base.white : base.black).apply(
      fontFamily: fontFamily,
      bodyColor: p.ink,
      displayColor: p.ink,
    );
    TextStyle? weight(TextStyle? s, FontWeight w) => s?.copyWith(fontWeight: w);
    final textTheme = text.copyWith(
      displayLarge: weight(text.displayLarge, FontWeight.w800),
      displayMedium: weight(text.displayMedium, FontWeight.w800),
      displaySmall: weight(text.displaySmall, FontWeight.w800),
      headlineLarge: weight(text.headlineLarge, FontWeight.w800),
      headlineMedium: weight(text.headlineMedium, FontWeight.w800),
      headlineSmall: weight(text.headlineSmall, FontWeight.w800),
      titleLarge: weight(text.titleLarge, FontWeight.w700),
      titleMedium: weight(text.titleMedium, FontWeight.w700),
      titleSmall: weight(text.titleSmall, FontWeight.w700),
      labelLarge: weight(text.labelLarge, FontWeight.w700),
      labelMedium: weight(text.labelMedium, FontWeight.w700),
    );

    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(buttonRadius)),
    );
    const minButton = Size(64, 48);
    final filled = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? p.mist : p.lakeFill,
      ),
      // White on light Mist is ~1.9:1; ink keeps disabled labels readable.
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) && !dark ? p.ink : Colors.white,
      ),
      shape: const WidgetStatePropertyAll(buttonShape),
      minimumSize: const WidgetStatePropertyAll(minButton),
      textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: p.canvas,
      // UserAvatar's default fill; unset, dark mode falls back to the
      // surface colour and the avatar disappears into the background.
      primaryColor: p.lakeFill,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: p.canvas,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(cardRadius)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filled),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: filled.copyWith(elevation: const WidgetStatePropertyAll(0)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          side: BorderSide(color: p.mist),
          shape: buttonShape,
          minimumSize: minButton,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.lake,
          minimumSize: minButton,
          textStyle: textTheme.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.lakeFill,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(cardRadius)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        labelStyle: TextStyle(color: p.mutedInk),
        hintStyle: TextStyle(color: p.mutedInk),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(inputRadius)),
          borderSide: BorderSide(color: p.mist),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(inputRadius)),
          borderSide: BorderSide(color: p.mist),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(inputRadius)),
          borderSide: BorderSide(color: p.lake, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(sheetRadius),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(cardRadius)),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.mist, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.canvas),
      ),
    );
  }
}

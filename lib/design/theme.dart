import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const _sans = 'Geist';
const _mono = 'GeistMono';

const _tabular = [FontFeature.tabularFigures()];

/// Escala tipográfica. Geist para texto e títulos, Geist Mono para números e
/// rótulos técnicos (tempos, contagens, legendas em caixa alta).
abstract final class Type {
  static const display = TextStyle(
    fontFamily: _sans,
    fontSize: 44,
    height: 1.04,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.8,
    color: Tone.text,
  );
  static const h1 = TextStyle(
    fontFamily: _sans,
    fontSize: 32,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.1,
    color: Tone.text,
  );
  static const h2 = TextStyle(
    fontFamily: _sans,
    fontSize: 24,
    height: 1.18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
    color: Tone.text,
  );
  static const h3 = TextStyle(
    fontFamily: _sans,
    fontSize: 19,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: Tone.text,
  );
  static const title = TextStyle(
    fontFamily: _sans,
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    color: Tone.text,
  );
  static const body = TextStyle(
    fontFamily: _sans,
    fontSize: 15,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.1,
    color: Tone.text,
  );
  static const small = TextStyle(
    fontFamily: _sans,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: Tone.textDim,
  );
  static const button = TextStyle(
    fontFamily: _sans,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: Tone.text,
  );
  static const mono = TextStyle(
    fontFamily: _mono,
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w400,
    color: Tone.textDim,
    fontFeatures: _tabular,
  );

  /// Legenda técnica em caixa alta (escreva o texto já em maiúsculas).
  static const eyebrow = TextStyle(
    fontFamily: _mono,
    fontSize: 11,
    height: 1.3,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.0,
    color: Tone.textMute,
    fontFeatures: _tabular,
  );
}

extension ResonanceThemeContext on BuildContext {
  TextTheme get tt => Theme.of(this).textTheme;
  TextStyle get dimStyle => Type.small;
}

/// Tema único do app: somente escuro.
ThemeData buildTheme({bool desktop = false}) {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Tone.text,
    onPrimary: Tone.inverse,
    secondary: Tone.accent,
    onSecondary: Tone.onAccent,
    error: Tone.text,
    onError: Tone.inverse,
    surface: Tone.bg,
    onSurface: Tone.text,
    onSurfaceVariant: Tone.textDim,
    outline: Tone.lineStrong,
    outlineVariant: Tone.line,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: Tone.bg,
    surfaceContainerLow: Tone.s1,
    surfaceContainer: Tone.s2,
    surfaceContainerHigh: Tone.s3,
    surfaceContainerHighest: Tone.s4,
    inverseSurface: Tone.text,
    onInverseSurface: Tone.inverse,
  );

  const textTheme = TextTheme(
    displayLarge: Type.display,
    displayMedium: Type.display,
    displaySmall: Type.h1,
    headlineLarge: Type.display,
    headlineMedium: Type.h1,
    headlineSmall: Type.h2,
    titleLarge: Type.h3,
    titleMedium: Type.title,
    titleSmall: TextStyle(
      fontFamily: _sans,
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
      color: Tone.text,
    ),
    bodyLarge: Type.body,
    bodyMedium: TextStyle(
      fontFamily: _sans,
      fontSize: 14,
      height: 1.45,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.05,
      color: Tone.text,
    ),
    bodySmall: Type.small,
    labelLarge: Type.button,
    labelMedium: Type.mono,
    labelSmall: Type.eyebrow,
  );

  final squircle = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(Rad.md),
  );
  final hover = Tone.white(desktop ? 0.06 : 0.04);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: _sans,
    scaffoldBackgroundColor: Tone.bg,
    canvasColor: Tone.bg,
    textTheme: textTheme,
    visualDensity: desktop ? VisualDensity.compact : VisualDensity.standard,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: Tone.white(0.05),
    hoverColor: hover,
    focusColor: Tone.white(0.1),
    dividerTheme: const DividerThemeData(
      color: Tone.line,
      thickness: 1,
      space: 1,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Tone.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: Tone.text,
      centerTitle: false,
      titleTextStyle: Type.h3,
    ),
    iconTheme: const IconThemeData(color: Tone.text, size: 24),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Tone.text,
        minimumSize: Size.square(desktop ? 36 : 44),
        iconSize: desktop ? 22 : 24,
        shape: const CircleBorder(),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tone.text,
        foregroundColor: Tone.inverse,
        disabledBackgroundColor: Tone.s3,
        disabledForegroundColor: Tone.textMute,
        minimumSize: Size(64, desktop ? 40 : 48),
        shape: const StadiumBorder(),
        textStyle: Type.button,
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tone.text,
        disabledForegroundColor: Tone.textMute,
        side: const BorderSide(color: Tone.lineStrong),
        minimumSize: Size(64, desktop ? 40 : 48),
        shape: const StadiumBorder(),
        textStyle: Type.button,
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Tone.text,
        disabledForegroundColor: Tone.textMute,
        minimumSize: Size(64, desktop ? 40 : 48),
        shape: const StadiumBorder(),
        textStyle: Type.button,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: const WidgetStatePropertyAll(BorderSide(color: Tone.line)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? Tone.text : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Tone.inverse : Tone.text,
        ),
        textStyle: const WidgetStatePropertyAll(Type.button),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Tone.s2,
      selectedColor: Tone.text,
      disabledColor: Tone.s1,
      side: const BorderSide(color: Tone.line),
      shape: const StadiumBorder(),
      labelStyle: Type.button.copyWith(fontWeight: FontWeight.w500),
      secondaryLabelStyle: Type.button.copyWith(color: Tone.inverse),
      iconTheme: const IconThemeData(size: 18),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tone.s2,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: textTheme.bodyMedium!.copyWith(color: Tone.textDim),
      floatingLabelStyle: Type.eyebrow.copyWith(color: Tone.textDim),
      hintStyle: textTheme.bodyMedium!.copyWith(color: Tone.textMute),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        borderSide: const BorderSide(color: Tone.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        borderSide: const BorderSide(color: Tone.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        borderSide: const BorderSide(color: Tone.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        borderSide: const BorderSide(color: Tone.text),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        borderSide: const BorderSide(color: Tone.text, width: 1.5),
      ),
      counterStyle: Type.eyebrow,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Tone.accent,
      selectionColor: Tone.accent.withValues(alpha: 0.28),
      selectionHandleColor: Tone.accent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Tone.s2,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(Rad.xl),
        side: const BorderSide(color: Tone.line),
      ),
      titleTextStyle: Type.h3,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: Tone.textDim),
      insetPadding: const EdgeInsets.all(24),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Tone.s2,
      modalBackgroundColor: Tone.s2,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: Color(0xA6000000),
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: Tone.lineStrong,
      dragHandleSize: Size(36, 4),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Rad.xl)),
        side: BorderSide(color: Tone.line),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Tone.s3,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        side: const BorderSide(color: Tone.line),
      ),
      textStyle: textTheme.bodyMedium,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Tone.s4,
      contentTextStyle: textTheme.bodyMedium,
      actionTextColor: Tone.accent,
      elevation: 0,
      width: null,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(Rad.md),
        side: const BorderSide(color: Tone.lineStrong),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: ShapeDecoration(
        color: Tone.s4,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Rad.sm),
          side: const BorderSide(color: Tone.line),
        ),
      ),
      textStyle: Type.small.copyWith(color: Tone.text),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: Tone.text,
      textColor: Tone.text,
      titleTextStyle: Type.title,
      subtitleTextStyle: Type.small,
      shape: squircle,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? Tone.accent : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Tone.onAccent),
      side: const BorderSide(color: Tone.lineStrong, width: 1.5),
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(7)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Tone.onAccent : Tone.textDim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Tone.accent : Tone.s4,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Tone.accent : Tone.lineStrong,
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: Tone.accent,
      inactiveTrackColor: Tone.s4,
      thumbColor: Tone.text,
      overlayColor: Tone.white(0.10),
      trackShape: const RoundedRectSliderTrackShape(),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 7,
        elevation: 0,
        pressedElevation: 0,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      valueIndicatorColor: Tone.s4,
      valueIndicatorTextStyle: Type.mono.copyWith(color: Tone.text),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Tone.accent,
      linearTrackColor: Tone.s4,
      circularTrackColor: Colors.transparent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => Tone.white(s.contains(WidgetState.hovered) ? 0.34 : 0.2),
      ),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbVisibility: const WidgetStatePropertyAll(false),
      interactive: true,
    ),
  );
}

import 'package:material_ui/material_ui.dart';

/// Sistema visual do RESONANCE: preto e branco puros, herdados da logo.
/// Sem cor de destaque: hierarquia por peso, tamanho e contraste.
/// Assinatura: cantos chanfrados na diagonal (os cortes inclinados do "R") e
/// barras inclinadas e segmentadas (os traços fragmentados da logo).
@immutable
class RTheme extends ThemeExtension<RTheme> {
  const RTheme({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.text,
    required this.textDim,
    required this.inverse,
    required this.danger,
  });

  final bool isDark;
  final Color bg, surface, surfaceHigh, outline, text, textDim, inverse, danger;

  static const dark = RTheme(
    isDark: true,
    bg: Color(0xFF000000),
    surface: Color(0xFF0E0E0E),
    surfaceHigh: Color(0xFF1B1B1B),
    outline: Color(0xFF333333),
    text: Color(0xFFFFFFFF),
    textDim: Color(0xFFA6A6A6),
    inverse: Color(0xFF000000),
    danger: Color(0xFFFF7A7A),
  );

  static const light = RTheme(
    isDark: false,
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFF4F4F4),
    surfaceHigh: Color(0xFFE9E9E9),
    outline: Color(0xFFCFCFCF),
    text: Color(0xFF000000),
    textDim: Color(0xFF5C5C5C),
    inverse: Color(0xFFFFFFFF),
    danger: Color(0xFFB3261E),
  );

  /// Chanfro diagonal em dois cantos opostos, como os cortes da logo.
  ShapeBorder cut(double r, {bool flip = false}) => BeveledRectangleBorder(
    borderRadius: flip
        ? BorderRadius.only(
            topRight: Radius.circular(r),
            bottomLeft: Radius.circular(r),
          )
        : BorderRadius.only(
            topLeft: Radius.circular(r),
            bottomRight: Radius.circular(r),
          ),
  );

  @override
  RTheme copyWith() => this;

  @override
  RTheme lerp(ThemeExtension<RTheme>? other, double t) =>
      t < 0.5 ? this : (other as RTheme? ?? this);
}

extension RThemeContext on BuildContext {
  RTheme get rt => Theme.of(this).extension<RTheme>()!;
  TextTheme get tt => Theme.of(this).textTheme;
  TextStyle get dimStyle => tt.bodySmall!.copyWith(color: rt.textDim);
}

const _tabular = [FontFeature.tabularFigures()];

/// [desktop] ajusta densidade, rolagem, dicas e foco para mouse e teclado.
ThemeData buildTheme(RTheme c, {bool desktop = false}) {
  final brightness = c.isDark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.text,
    onPrimary: c.inverse,
    secondary: c.text,
    onSecondary: c.inverse,
    error: c.danger,
    onError: c.inverse,
    surface: c.bg,
    onSurface: c.text,
    onSurfaceVariant: c.textDim,
    outline: c.outline,
    outlineVariant: c.outline,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surfaceHigh,
    surfaceContainerHighest: c.surfaceHigh,
    inverseSurface: c.text,
    onInverseSurface: c.inverse,
  );

  TextStyle s(
    double size,
    FontWeight w, {
    double ls = 0,
    double h = 1.25,
    Color? color,
    bool tab = false,
  }) => TextStyle(
    fontSize: size,
    fontWeight: w,
    letterSpacing: ls,
    height: h,
    color: color ?? c.text,
    fontFeatures: tab ? _tabular : null,
  );

  // Escala Material 3 mapeada para papéis; pesos altos dão a voz da marca.
  final textTheme = TextTheme(
    headlineLarge: s(32, FontWeight.w800, ls: -0.8, h: 1.1),
    headlineMedium: s(28, FontWeight.w800, ls: -0.6, h: 1.12),
    headlineSmall: s(24, FontWeight.w800, ls: -0.4, h: 1.15),
    titleLarge: s(20, FontWeight.w700, ls: -0.2),
    titleMedium: s(16, FontWeight.w600, ls: 0, h: 1.3),
    titleSmall: s(14, FontWeight.w600, h: 1.3),
    bodyLarge: s(16, FontWeight.w400, h: 1.45),
    bodyMedium: s(14, FontWeight.w400, h: 1.45),
    bodySmall: s(12.5, FontWeight.w400, h: 1.4, color: c.textDim),
    labelLarge: s(14, FontWeight.w700, ls: 0.1),
    labelMedium: s(12, FontWeight.w600, ls: 0.2, color: c.textDim, tab: true),
    labelSmall: s(11, FontWeight.w600, ls: 0.2, color: c.textDim),
  );

  final buttonShape = WidgetStatePropertyAll<OutlinedBorder>(
    BeveledRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(14),
        bottomRight: const Radius.circular(14),
      ),
    ),
  );
  const buttonSize = WidgetStatePropertyAll(Size(64, 48));

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    extensions: [c],
    textTheme: textTheme,
    splashFactory: InkRipple.splashFactory,
    splashColor: c.text.withValues(alpha: 0.10),
    highlightColor: c.text.withValues(alpha: 0.06),
    dividerTheme: DividerThemeData(color: c.outline, thickness: 1, space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: c.text,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(48, 48),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(c.text),
        foregroundColor: WidgetStatePropertyAll(c.inverse),
        shape: buttonShape,
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(c.text),
        side: WidgetStatePropertyAll(BorderSide(color: c.text, width: 1.2)),
        shape: buttonShape,
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(c.text),
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: buttonShape,
        side: WidgetStatePropertyAll(BorderSide(color: c.outline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.text : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.inverse : c.text,
        ),
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: textTheme.bodyMedium!.copyWith(color: c.textDim),
      floatingLabelStyle: textTheme.labelMedium!.copyWith(color: c.text),
      hintStyle: textTheme.bodyMedium!.copyWith(color: c.textDim),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.outline),
      ),
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.text, width: 2),
      ),
      errorBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.danger),
      ),
      focusedErrorBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.danger, width: 2),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.text,
      selectionColor: c.text.withValues(alpha: 0.25),
      selectionHandleColor: c.text,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.surfaceHigh,
      indicatorShape: BeveledRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(12),
          bottomRight: const Radius.circular(12),
        ),
      ),
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => textTheme.labelMedium!.copyWith(
          color: s.contains(WidgetState.selected) ? c.text : c.textDim,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? c.text : c.textDim,
          size: 24,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: c.cut(20),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surface,
      showDragHandle: true,
      dragHandleColor: c.outline,
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: const Radius.circular(24)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: c.cut(12),
      textStyle: textTheme.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: c.inverse),
      actionTextColor: c.inverse,
      shape: c.cut(10),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.text,
      foregroundColor: c.inverse,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: c.cut(16),
      extendedTextStyle: textTheme.labelLarge,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.text,
      textColor: c.text,
      titleTextStyle: textTheme.titleMedium,
      subtitleTextStyle: textTheme.bodySmall,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.text : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(c.inverse),
      side: BorderSide(color: c.textDim, width: 1.5),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.inverse : c.textDim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.text : c.surfaceHigh,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.text : c.outline,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.text,
      linearTrackColor: c.outline,
    ),
  );
  return desktop ? _desktopTweaks(base, c, textTheme) : base;
}

ThemeData _desktopTweaks(ThemeData base, RTheme c, TextTheme textTheme) {
  const compact = WidgetStatePropertyAll(Size(56, 40));
  final cutButton = WidgetStatePropertyAll<OutlinedBorder>(
    BeveledRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(10),
        bottomRight: const Radius.circular(10),
      ),
    ),
  );
  return base.copyWith(
    visualDensity: VisualDensity.compact,
    hoverColor: c.text.withValues(alpha: 0.07),
    focusColor: c.text.withValues(alpha: 0.12),
    splashFactory: NoSplash.splashFactory,
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => c.textDim.withValues(
          alpha: s.contains(WidgetState.hovered) ? 0.7 : 0.4,
        ),
      ),
      thickness: const WidgetStatePropertyAll(8),
      radius: Radius.zero,
      thumbVisibility: const WidgetStatePropertyAll(false),
      interactive: true,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      decoration: ShapeDecoration(color: c.text, shape: c.cut(6)),
      textStyle: textTheme.labelMedium!.copyWith(
        color: c.inverse,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(36, 36),
        iconSize: 22,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.filledButtonTheme.style!.copyWith(
        minimumSize: compact,
        shape: cutButton,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: base.outlinedButtonTheme.style!.copyWith(
        minimumSize: compact,
        shape: cutButton,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: base.textButtonTheme.style!.copyWith(minimumSize: compact),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      elevation: 0,
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(12),
          bottomRight: const Radius.circular(12),
        ),
        side: BorderSide(color: c.outline),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(22),
          bottomRight: const Radius.circular(22),
        ),
        side: BorderSide(color: c.outline),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: c.text,
      inactiveTrackColor: c.outline,
      thumbColor: c.text,
      overlayColor: c.text.withValues(alpha: 0.1),
      trackShape: const RectangularSliderTrackShape(),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        elevation: 0,
        pressedElevation: 0,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
    ),
  );
}

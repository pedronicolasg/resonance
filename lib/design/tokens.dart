import 'package:material_ui/material_ui.dart';

/// Tokens do sistema visual "Sinal": preto, branco e uma única cor de destaque, o
/// violeta #8C7BFF. O violeta marca só o que está vivo: a faixa
/// em reprodução, o progresso, a seleção e o foco. Todo o resto é preto e branco.
abstract final class Tone {
  // Superfícies, do fundo para a frente.
  static const bg = Color(0xFF000000);
  static const s1 = Color(0xFF09090A);
  static const s2 = Color(0xFF111113);
  static const s3 = Color(0xFF1A1A1D);
  static const s4 = Color(0xFF242428);

  // Contornos finos (branco com transparência, para funcionar sobre qualquer superfície).
  static const lineSoft = Color(0x0FFFFFFF); // 6%
  static const line = Color(0x1FFFFFFF); // 12%
  static const lineStrong = Color(0x3DFFFFFF); // 24%

  // Texto.
  static const text = Color(0xFFFFFFFF);
  static const textDim = Color(0xFFA3A3A8);
  static const textMute = Color(0xFF7A7A80);
  static const inverse = Color(0xFF000000);

  /// Único tom colorido da interface.
  static const accent = Color(0xFF8C7BFF);

  /// Texto sobre o violeta.
  static const onAccent = Color(0xFF000000);

  static Color accentSoft([double a = 0.14]) => accent.withValues(alpha: a);
  static Color white(double a) => Colors.white.withValues(alpha: a);
}

/// Espaçamento em grade de 4.
abstract final class Sp {
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 20.0;
  static const x6 = 24.0;
  static const x8 = 32.0;
  static const x10 = 40.0;
  static const x12 = 48.0;
  static const x16 = 64.0;
}

/// Raios de borda (usados com cantos contínuos, "superelipse").
abstract final class Rad {
  static const xs = 6.0;
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

/// Duração e curvas. Curvas de desaceleração forte: a interface responde na hora
/// e assenta suave.
abstract final class Motion {
  static const instant = Duration(milliseconds: 90);
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 380);
  static const expand = Duration(milliseconds: 460);

  static const out = Cubic(0.23, 1, 0.32, 1); // easeOutQuint suave
  static const inOut = Cubic(0.77, 0, 0.175, 1);
  static const emphasized = Cubic(0.2, 0, 0, 1);

  /// Zero quando o sistema pede para reduzir animações.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);
}

/// Classes de largura. Mobile < 600, tablet < 1024, desktop a partir daí.
enum Screen {
  compact,
  medium,
  expanded;

  static const double mediumFrom = 600;
  static const double expandedFrom = 1024;

  static Screen ofWidth(double w) => w >= expandedFrom
      ? Screen.expanded
      : (w >= mediumFrom ? Screen.medium : Screen.compact);

  static Screen of(BuildContext context) =>
      ofWidth(MediaQuery.sizeOf(context).width);

  bool get isCompact => this == Screen.compact;
}

/// Margem lateral do conteúdo por classe de largura.
double gutterFor(double width) =>
    width >= Screen.expandedFrom ? 32 : (width >= Screen.mediumFrom ? 24 : 20);

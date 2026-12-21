import 'package:material_ui/material_ui.dart';

import '../../core/cover_color.dart';
import '../../design/design.dart';

/// Cor viva da capa que está tocando, para quem quiser combinar com ela (a
/// barra de progresso, por exemplo). Null sem "Tom da capa" ou com capa sem cor.
class CoverAccent extends InheritedWidget {
  const CoverAccent({super.key, required this.color, required super.child});
  final Color? color;

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoverAccent>()?.color;

  @override
  bool updateShouldNotify(CoverAccent old) => old.color != color;
}

/// Fundo que veste a tela "Tocando" com as cores da capa (quando "Tom da capa"
/// está ligado): um degradê vivo da cor dominante para a segunda cor e um brilho
/// atrás da capa. Capas sem cor (preto e branco) ganham um tom de cinza.
class CoverTint extends StatefulWidget {
  const CoverTint({
    super.key,
    required this.path,
    required this.child,
    this.glow = const Alignment(0, -0.45),
  });
  final String? path;
  final Widget child;

  /// Onde fica o brilho (no centro da capa).
  final Alignment glow;

  @override
  State<CoverTint> createState() => _CoverTintState();
}

class _CoverTintState extends State<CoverTint> {
  CoverPalette? _palette;
  String? _loaded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoverTint old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  void _load() {
    final p = widget.path;
    if (p == null) {
      _palette = null;
      _loaded = null;
      return;
    }
    if (p == _loaded) return;
    _loaded = p;
    paletteFromFile(p).then((pal) {
      if (mounted && widget.path == p) setState(() => _palette = pal);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = widget.path == null ? null : _palette;
    var top = Tone.bg;
    var mid = Tone.bg;
    var glow = const Color(0x00000000);
    Color? accent;
    final primary = pal?.primary;
    if (pal != null && primary != null) {
      final second = pal.secondary ?? primary;
      top = backdropTone(primary, lightness: 0.30);
      mid = Color.lerp(Tone.bg, backdropTone(second, lightness: 0.2), 0.9)!;
      glow = primary.withValues(alpha: 0.42);
      accent = brightTone(primary);
    } else if (pal != null) {
      // Sem cor na capa: o brilho dela vira um cinza bem mais presente que antes.
      final v = (pal.luma * 255 * 0.7).round().clamp(0, 255);
      top = Color.lerp(Tone.bg, Color.fromARGB(255, v, v, v), 0.55)!;
      mid = Color.lerp(Tone.bg, top, 0.35)!;
      glow = Color.fromARGB(70, v, v, v);
    }
    final time = Motion.of(context, const Duration(milliseconds: 700));
    return CoverAccent(
      color: accent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedContainer(
            duration: time,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, mid, Tone.bg],
                stops: const [0, 0.55, 0.95],
              ),
            ),
          ),
          AnimatedContainer(
            duration: time,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: widget.glow,
                radius: 0.85,
                colors: [glow, glow.withValues(alpha: 0)],
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

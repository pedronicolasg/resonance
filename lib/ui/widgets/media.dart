import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';

/// Largura de decodificação da capa. Arredondada para múltiplos de 128 px: tamanhos
/// parecidos compartilham a mesma imagem decodificada (e o pré-carregamento da
/// próxima capa acerta o tamanho). Com folga para capas 16:9, cujo corte quadrado
/// usa a altura.
int coverCacheWidth(double size, double dpr) =>
    ((size * dpr * 16 / 9) / 128).ceil().clamp(1, 24) * 128;

/// Capa quadrada com cantos contínuos e contorno fino. Sem imagem, mostra uma
/// arte padrão feita de barras inclinadas (as da logo), única por álbum.
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.track,
    required this.size,
    this.radius = Rad.sm,
    this.playing,
  });

  final Track? track;
  final double size;
  final double radius;

  /// null = sem indicador; true/false = faixa atual (tocando/pausada).
  final bool? playing;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fallback = _DefaultArt(seed: t?.album ?? '', size: size);
    Widget body = t == null
        ? fallback
        : FutureBuilder<String?>(
            future: AppScope.of(context).artwork.pathFor(t),
            // Capa já resolvida (do álbum ou da própria faixa): aparece no
            // primeiro quadro, sem piscar a arte padrão.
            initialData: AppScope.of(context).artwork.peek(t),
            builder: (context, snap) {
              final path = snap.data;
              if (path == null) return fallback;
              return Image.file(
                File(path),
                fit: BoxFit.cover,
                // Folga para capas 16:9: o corte quadrado usa a altura.
                cacheWidth: coverCacheWidth(size, dpr),
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                frameBuilder: (context, child, frame, sync) => sync
                    ? child
                    : AnimatedOpacity(
                        opacity: frame == null ? 0 : 1,
                        duration: Motion.of(context, Motion.base),
                        child: child,
                      ),
                errorBuilder: (_, _, _) => fallback,
              );
            },
          );
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: Tone.white(0.1)),
          ),
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Stack(
            fit: StackFit.expand,
            children: [
              body,
              if (playing != null) ...[
                const ColoredBox(color: Color(0x99000000)),
                Center(
                  child: PlayingBars(
                    animating: playing!,
                    size: size * 0.38,
                    color: Tone.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DefaultArt extends StatelessWidget {
  const _DefaultArt({required this.seed, required this.size});
  final String seed;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DefaultArtPainter(seed.hashCode.abs()),
  );
}

class _DefaultArtPainter extends CustomPainter {
  _DefaultArtPainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.5),
          radius: 1.3,
          colors: [Tone.s4, Tone.s2],
        ).createShader(Offset.zero & size),
    );
    // Anéis finos, como os sulcos de um disco.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Tone.white(0.05);
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(size.center(Offset.zero), w * (0.2 + i * 0.12), ring);
    }
    final skew = w * 0.14;
    const bars = 3;
    final bw = w * 0.15;
    final gap = w * 0.06;
    final total = bars * bw + (bars - 1) * gap;
    final x0 = (w - total) / 2 - skew / 2;
    final paint = Paint()..color = Tone.white(0.2);
    for (var i = 0; i < bars; i++) {
      final frac = 0.32 + ((seed >> (i * 4)) % 5) * 0.09;
      final h = w * frac.clamp(0.32, 0.68);
      final x = x0 + i * (bw + gap);
      final bottom = w * 0.74;
      canvas.drawPath(
        Path()
          ..moveTo(x + skew, bottom - h)
          ..lineTo(x + skew + bw, bottom - h)
          ..lineTo(x + bw, bottom)
          ..lineTo(x, bottom)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DefaultArtPainter old) => old.seed != seed;
}

/// Barras inclinadas de "tocando". Pausa e respeita "reduzir animações".
class PlayingBars extends StatefulWidget {
  const PlayingBars({
    super.key,
    required this.animating,
    this.size = 16,
    this.color = Tone.accent,
  });
  final bool animating;
  final double size;
  final Color color;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PlayingBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.animating && !Motion.reduced(context)) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _BarsPainter(
            _ctrl.isAnimating ? _ctrl.value : null,
            widget.color,
          ),
        ),
      ),
    ),
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.color);
  final double? t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final skew = size.width * 0.18;
    final bw = size.width * 0.2;
    final gap = size.width * 0.1;
    final paint = Paint()..color = color;
    for (var i = 0; i < 3; i++) {
      final f = t == null
          ? 0.55
          : 0.3 + 0.7 * ((math.sin(t! * 2 * math.pi + i * 1.9) + 1) / 2);
      final h = size.height * f;
      final x = i * (bw + gap);
      canvas.drawPath(
        Path()
          ..moveTo(x + skew, size.height - h)
          ..lineTo(x + skew + bw, size.height - h)
          ..lineTo(x + bw, size.height)
          ..lineTo(x, size.height)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.color != color;
}

/// Faixa atual (chave) e se está tocando, a partir do handler.
class NowPlayingKey extends StatelessWidget {
  const NowPlayingKey({super.key, required this.builder});
  final Widget Function(BuildContext, String? currentKey, bool playing) builder;

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, itemSnap) => StreamBuilder<bool>(
        stream: handler.playbackState.map((s) => s.playing).distinct(),
        builder: (context, playSnap) => builder(
          context,
          itemSnap.data?.extras?['key'] as String?,
          playSnap.data ?? false,
        ),
      ),
    );
  }
}

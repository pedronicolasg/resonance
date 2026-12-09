import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';

/// A marca (R). A imagem original é branca sobre preto; no tema claro invertemos,
/// então ela se funde ao fundo da tela nos dois temas. Use sobre `bg`.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});
  final double size;

  static const _invert = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255, //
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = context.rt.isDark;
    Widget img = Transform.scale(
      scale: 2.2,
      child: Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      ),
    );
    if (!dark) img = ColorFiltered(colorFilter: _invert, child: img);
    return Semantics(
      label: 'RESONANCE',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: ClipRect(child: img),
        ),
      ),
    );
  }
}

/// Capa quadrada com chanfros diagonais. Sem capa: arte padrão feita de barras
/// inclinadas, única por álbum, na linguagem da logo.
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.track,
    required this.size,
    this.cut = 10,
    this.playing,
  });
  final Track? track;
  final double size;
  final double cut;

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
            builder: (context, snap) {
              final path = snap.data;
              if (path == null) return fallback;
              return Image.file(
                File(path),
                fit: BoxFit.cover,
                // Folga para capas 16:9: o corte quadrado usa a altura, que não pode ser esticada.
                cacheWidth: (size * dpr * 16 / 9).round(),
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              );
            },
          );
    if (playing != null) {
      body = Stack(
        fit: StackFit.expand,
        children: [
          body,
          ColoredBox(color: Colors.black.withValues(alpha: 0.6)),
          Center(
            child: PlayingBars(
              animating: playing!,
              size: size * 0.4,
              color: Colors.white,
            ),
          ),
        ],
      );
    }
    return ClipPath(
      clipper: ShapeBorderClipper(shape: context.rt.cut(cut)),
      child: SizedBox(width: size, height: size, child: body),
    );
  }
}

class _DefaultArt extends StatelessWidget {
  const _DefaultArt({required this.seed, required this.size});
  final String seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return CustomPaint(
      size: Size.square(size),
      painter: _DefaultArtPainter(
        seed.hashCode.abs(),
        c.surfaceHigh,
        c.textDim.withValues(alpha: 0.55),
      ),
    );
  }
}

class _DefaultArtPainter extends CustomPainter {
  _DefaultArtPainter(this.seed, this.bg, this.fg);
  final int seed;
  final Color bg, fg;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final w = size.width;
    final skew = w * 0.16;
    const bars = 3;
    final bw = w * 0.17;
    final gap = w * 0.07;
    final total = bars * bw + (bars - 1) * gap;
    final x0 = (w - total) / 2 - skew / 2;
    final paint = Paint()..color = fg;
    for (var i = 0; i < bars; i++) {
      final frac =
          0.34 + ((seed >> (i * 4)) % 5) * 0.1; // altura estável por álbum
      final h = w * frac.clamp(0.34, 0.74);
      final x = x0 + i * (bw + gap);
      final bottom = w * 0.78;
      final path = Path()
        ..moveTo(x + skew, bottom - h)
        ..lineTo(x + skew + bw, bottom - h)
        ..lineTo(x + bw, bottom)
        ..lineTo(x, bottom)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_DefaultArtPainter old) =>
      old.seed != seed || old.bg != bg || old.fg != fg;
}

/// Barras animadas de "tocando". Respeita a opção do sistema de reduzir animações.
class PlayingBars extends StatefulWidget {
  const PlayingBars({
    super.key,
    required this.animating,
    this.size = 16,
    this.color,
  });
  final bool animating;
  final double size;
  final Color? color;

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
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (widget.animating && !reduce) {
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
  Widget build(BuildContext context) {
    final color = widget.color ?? context.rt.text;
    final s = widget.size;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) => CustomPaint(
          size: Size.square(s),
          painter: _BarsPainter(_ctrl.isAnimating ? _ctrl.value : null, color),
        ),
      ),
    );
  }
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
          ? 0.6
          : 0.35 + 0.65 * ((_wave(t! * 2 * 3.14159265 + i * 1.9) + 1) / 2);
      final h = size.height * f;
      final x = i * (bw + gap);
      final path = Path()
        ..moveTo(x + skew, size.height - h)
        ..lineTo(x + skew + bw, size.height - h)
        ..lineTo(x + bw, size.height)
        ..lineTo(x, size.height)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  double _wave(double x) {
    // seno por série curta (evita importar dart:math só para isto)
    x = x % (2 * 3.14159265);
    if (x > 3.14159265) x -= 2 * 3.14159265;
    final x3 = x * x * x;
    return x - x3 / 6 + x3 * x * x / 120;
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.color != color;
}

/// Estados vazios, de erro e de permissão: dizem o que houve e o que fazer.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const [],
  });
  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 36, color: c.text),
              const SizedBox(height: 16),
              Text(title, style: context.tt.headlineSmall),
              const SizedBox(height: 8),
              Text(
                message,
                style: context.tt.bodyMedium!.copyWith(color: c.textDim),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Wrap(spacing: 12, runSpacing: 12, children: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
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

/// Botão de reprodução: bloco sólido com chanfros, como o "R".
class PlayBlock extends StatelessWidget {
  const PlayBlock({
    super.key,
    required this.playing,
    required this.onPressed,
    this.size = 72,
    this.loading = false,
  });
  final bool playing;
  final bool loading;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Semantics(
      button: true,
      label: playing ? 'Pausar' : 'Reproduzir',
      child: Material(
        color: c.text,
        shape: c.cut(size * 0.28),
        child: InkWell(
          customBorder: c.cut(size * 0.28),
          onTap: onPressed,
          child: SizedBox(
            width: size < 48 ? 48 : size,
            height: size < 48 ? 48 : size,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: size * 0.36,
                      height: size * 0.36,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: c.inverse,
                      ),
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey(playing),
                        color: c.inverse,
                        size: size * 0.54,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Painel de opções: bottom sheet no celular; caixa centralizada no computador
/// (telas largas), onde uma folha colada na base ficaria distante do mouse.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 900) {
    return showDialog<T>(
      context: context,
      builder: (dialog) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: size.height * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: builder(dialog),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    builder: builder,
  );
}

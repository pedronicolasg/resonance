import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import 'cover_tint.dart';

/// Barras inclinadas animadas, na linguagem da logo, enquanto a música toca.
///
/// É uma animação decorativa: NÃO é calculada a partir do sinal de áudio (isso
/// exigiria a permissão de gravar áudio). Respeita "reduzir animações".
class AudioBars extends StatefulWidget {
  const AudioBars({
    super.key,
    required this.playing,
    this.height = 32,
    this.bars = 28,
  });
  final bool playing;
  final double height;
  final int bars;

  @override
  State<AudioBars> createState() => _AudioBarsState();
}

class _AudioBarsState extends State<AudioBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AudioBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.playing && !Motion.reduced(context)) {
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
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => CustomPaint(
            size: Size(double.infinity, widget.height),
            painter: _BarsPainter(
              t: _ctrl.isAnimating ? _ctrl.value : null,
              bars: widget.bars,
              color:
                  CoverAccent.maybeOf(context)?.withValues(alpha: 0.85) ??
                  Tone.white(0.34),
              idle: Tone.s4,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.t,
    required this.bars,
    required this.color,
    required this.idle,
  });
  final double? t;
  final int bars;
  final Color color;
  final Color idle;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final skew = h * 0.28;
    final step = (size.width - skew) / bars;
    final bw = step * 0.56;
    for (var i = 0; i < bars; i++) {
      final double f;
      if (t == null) {
        f = 0.14;
      } else {
        final a = t! * 2 * math.pi;
        f =
            0.22 +
            0.78 *
                ((math.sin(a * 3 + i * 0.7) * 0.5 + 0.5) * 0.55 +
                    (math.sin(a * 5 - i * 1.3) * 0.5 + 0.5) * 0.45);
      }
      final bh = h * f;
      final x = i * step;
      final path = Path()
        ..moveTo(x + skew, h - bh)
        ..lineTo(x + skew + bw, h - bh)
        ..lineTo(x + bw, h)
        ..lineTo(x, h)
        ..close();
      canvas.drawPath(path, Paint()..color = t == null ? idle : color);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.t != t || old.color != color || old.idle != idle || old.bars != bars;
}

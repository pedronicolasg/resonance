import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Barra de progresso/volume: trilho fino que engrossa ao tocar ou passar o
/// mouse, preenchimento violeta e marcador que aparece quando há interação.
/// Aceita toque, arraste e teclado (setas ajustam em passos).
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.onChangeStart,
    this.enabled = true,
    this.height = 20,
    this.step = 0.02,
    this.semanticLabel,
    this.semanticValue,
    this.activeColor = Tone.accent,
    this.range,
  });

  /// 0 a 1.
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final VoidCallback? onChangeStart;
  final bool enabled;

  /// Altura da área de toque.
  final double height;

  /// Passo das setas do teclado (fração).
  final double step;
  final String? semanticLabel;
  final String? semanticValue;
  final Color activeColor;

  /// Trecho marcado na barra (frações de 0 a 1), como o do Loop Bubble.
  final (double, double)? range;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  bool _hover = false, _drag = false, _focus = false;

  double _fraction(Offset local, double width) =>
      width <= 0 ? 0 : (local.dx / width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final active = _hover || _drag || _focus;
    final v = widget.value.clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      value: widget.semanticValue ?? '${(v * 100).round()}%',
      increasedValue: '${(((v + widget.step).clamp(0.0, 1.0)) * 100).round()}%',
      decreasedValue: '${(((v - widget.step).clamp(0.0, 1.0)) * 100).round()}%',
      onIncrease: widget.enabled
          ? () => widget.onChangeEnd?.call((v + widget.step).clamp(0.0, 1.0))
          : null,
      onDecrease: widget.enabled
          ? () => widget.onChangeEnd?.call((v - widget.step).clamp(0.0, 1.0))
          : null,
      child: Focus(
        canRequestFocus: widget.enabled,
        onFocusChange: (f) => setState(() => _focus = f),
        onKeyEvent: (node, e) {
          if (!widget.enabled || e is KeyUpEvent) return KeyEventResult.ignored;
          final k = e.logicalKey;
          double? next;
          if (k == LogicalKeyboardKey.arrowRight ||
              k == LogicalKeyboardKey.arrowUp) {
            next = v + widget.step;
          } else if (k == LogicalKeyboardKey.arrowLeft ||
              k == LogicalKeyboardKey.arrowDown) {
            next = v - widget.step;
          }
          // Com Ctrl/Cmd as setas pertencem aos atalhos globais do app.
          final mods = HardwareKeyboard.instance;
          if (next == null || mods.isControlPressed || mods.isMetaPressed) {
            return KeyEventResult.ignored;
          }
          widget.onChangeEnd?.call(next.clamp(0.0, 1.0));
          return KeyEventResult.handled;
        },
        child: MouseRegion(
          cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: widget.enabled
                    ? (d) => widget.onChangeEnd?.call(
                        _fraction(d.localPosition, w),
                      )
                    : null,
                onHorizontalDragStart: widget.enabled
                    ? (d) {
                        setState(() => _drag = true);
                        widget.onChangeStart?.call();
                        widget.onChanged(_fraction(d.localPosition, w));
                      }
                    : null,
                onHorizontalDragUpdate: widget.enabled
                    ? (d) => widget.onChanged(_fraction(d.localPosition, w))
                    : null,
                onHorizontalDragEnd: widget.enabled
                    ? (_) {
                        setState(() => _drag = false);
                        widget.onChangeEnd?.call(v);
                      }
                    : null,
                onHorizontalDragCancel: () => setState(() => _drag = false),
                child: SizedBox(
                  height: widget.height,
                  width: double.infinity,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: active ? 1 : 0),
                    duration: Motion.of(context, Motion.fast),
                    curve: Motion.out,
                    builder: (context, t, _) => CustomPaint(
                      painter: _SeekPainter(
                        value: v,
                        t: t,
                        enabled: widget.enabled,
                        color: widget.activeColor,
                        range: widget.range,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SeekPainter extends CustomPainter {
  _SeekPainter({
    required this.value,
    required this.t,
    required this.enabled,
    required this.color,
    this.range,
  });
  final double value, t;
  final bool enabled;
  final Color color;
  final (double, double)? range;

  @override
  void paint(Canvas canvas, Size size) {
    final thick = 3.0 + 3.0 * t;
    final y = size.height / 2;
    final r = Radius.circular(thick / 2);
    final track = RRect.fromLTRBR(
      0,
      y - thick / 2,
      size.width,
      y + thick / 2,
      r,
    );
    canvas.drawRRect(track, Paint()..color = Tone.white(0.16));
    if (!enabled) return;
    final x = size.width * value;
    if (x > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          y - thick / 2,
          x.clamp(thick, size.width),
          y + thick / 2,
          r,
        ),
        Paint()..color = color,
      );
    }
    final loop = range;
    if (loop != null) {
      final a = size.width * loop.$1.clamp(0.0, 1.0);
      final b = size.width * loop.$2.clamp(0.0, 1.0);
      final band = RRect.fromLTRBR(
        a,
        y - 6,
        b,
        y + 6,
        const Radius.circular(6),
      );
      canvas.drawRRect(band, Paint()..color = Tone.accentSoft(0.35));
      canvas.drawRRect(
        band,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Tone.accent,
      );
    }
    if (t > 0.01) {
      canvas.drawCircle(
        Offset(x.clamp(0, size.width), y),
        5.5 * t,
        Paint()..color = Tone.text,
      );
    }
  }

  @override
  bool shouldRepaint(_SeekPainter o) =>
      o.value != value ||
      o.t != t ||
      o.enabled != enabled ||
      o.color != color ||
      o.range != range;
}

/// Linha fina de progresso para o mini player (sem interação).
class ProgressHairline extends StatelessWidget {
  const ProgressHairline({super.key, required this.value, this.height = 2});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: Tone.white(0.12))),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: box.maxWidth * value.clamp(0.0, 1.0),
            child: const ColoredBox(color: Tone.accent),
          ),
        ],
      ),
    ),
  );
}

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Estado de interação entregue ao construtor de [Pressable].
@immutable
class PressState {
  const PressState({
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
  });
  final bool hovered, pressed, focused;
}

/// Base de toda superfície tocável: reduz a escala ao pressionar, mostra hover
/// no mouse, anel de foco no teclado e responde a Enter/Espaço. Substitui o
/// ripple por um retorno mais firme e barato.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.builder,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.onDoubleTap,
    this.scale = 0.97,
    this.semanticLabel,
    this.selected,
    this.focusNode,
    this.autofocus = false,
    this.focusRadius = Rad.md,
    this.cursor,
    this.excludeSemantics = false,
    this.container = false,
  });

  final Widget Function(BuildContext context, PressState state) builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onDoubleTap;

  /// Escala ao pressionar (1 desliga o efeito).
  final double scale;
  final String? semanticLabel;
  final bool? selected;
  final FocusNode? focusNode;
  final bool autofocus;
  final double focusRadius;
  final MouseCursor? cursor;
  final bool excludeSemantics;

  /// Mantém filhos interativos como nós separados (cartões com botões dentro).
  final bool container;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hovered = false, _pressed = false, _focused = false;

  bool get _enabled =>
      widget.onTap != null ||
      widget.onLongPress != null ||
      widget.onSecondaryTap != null;

  void _set({bool? hovered, bool? pressed, bool? focused}) {
    final h = hovered ?? _hovered;
    final p = pressed ?? _pressed;
    final f = focused ?? _focused;
    if (h == _hovered && p == _pressed && f == _focused) return;
    setState(() {
      _hovered = h;
      _pressed = p;
      _focused = f;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = PressState(
      hovered: _hovered && _enabled,
      pressed: _pressed,
      focused: _focused,
    );
    final scale = _pressed && !Motion.reduced(context) ? widget.scale : 1.0;

    Widget body = AnimatedScale(
      scale: scale,
      duration: _pressed ? Motion.instant : Motion.fast,
      curve: Motion.out,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.builder(context, state),
          if (_focused)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(widget.focusRadius),
                      side: const BorderSide(color: Tone.accent, width: 2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      onLongPress: widget.onLongPress,
      onSecondaryTap: widget.onSecondaryTap,
      onTapDown: _enabled ? (_) => _set(pressed: true) : null,
      onTapUp: (_) => _set(pressed: false),
      onTapCancel: () => _set(pressed: false),
      supportedDevices: const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      },
      child: body,
    );

    body = FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      mouseCursor:
          widget.cursor ??
          (_enabled ? SystemMouseCursors.click : MouseCursor.defer),
      onShowHoverHighlight: (v) => _set(hovered: v),
      onShowFocusHighlight: (v) => _set(focused: v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: body,
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      container: widget.container,
      explicitChildNodes: widget.container,
      excludeSemantics: widget.excludeSemantics,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: body,
    );
  }
}

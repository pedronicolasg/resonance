import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tokens.dart';
import 'pressable.dart';

enum AppButtonStyle { primary, outline, accent, ghost }

/// Botão de texto em pílula. Primário = branco sobre preto invertido.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = AppButtonStyle.primary,
    this.expand = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonStyle style;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final h = compact ? 38.0 : 48.0;
    return Pressable(
      onTap: onPressed,
      focusRadius: Rad.pill,
      scale: 0.96,
      builder: (context, st) {
        final (bg, fg, border) = switch (style) {
          AppButtonStyle.primary => (
            st.hovered ? const Color(0xFFE8E8EA) : Tone.text,
            Tone.inverse,
            Colors.transparent,
          ),
          AppButtonStyle.accent => (
            st.hovered ? const Color(0xFFA396FF) : Tone.accent,
            Tone.onAccent,
            Colors.transparent,
          ),
          AppButtonStyle.outline => (
            st.hovered ? Tone.white(0.07) : Colors.transparent,
            Tone.text,
            st.hovered ? Tone.white(0.5) : Tone.lineStrong,
          ),
          AppButtonStyle.ghost => (
            st.hovered ? Tone.white(0.08) : Colors.transparent,
            Tone.text,
            Colors.transparent,
          ),
        };
        return Opacity(
          opacity: enabled ? 1 : 0.38,
          child: AnimatedContainer(
            duration: Motion.fast,
            height: h,
            width: expand ? double.infinity : null,
            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 22),
            decoration: ShapeDecoration(
              color: bg,
              shape: StadiumBorder(side: BorderSide(color: border)),
            ),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.button.copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Botão circular só com ícone, no estilo dos botões de texto (para ações
/// secundárias quando a largura não comporta o rótulo).
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.style = AppButtonStyle.outline,
    this.compact = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final AppButtonStyle style;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = compact ? 38.0 : 48.0;
    final primary = style == AppButtonStyle.primary;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        focusRadius: s,
        scale: 0.92,
        builder: (context, st) => Opacity(
          opacity: onPressed == null ? 0.38 : 1,
          child: AnimatedContainer(
            duration: Motion.fast,
            width: s,
            height: s,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primary
                  ? Tone.text
                  : (st.hovered ? Tone.white(0.07) : Colors.transparent),
              border: Border.all(
                color: primary ? Colors.transparent : Tone.lineStrong,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: primary ? Tone.inverse : Tone.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão só de ícone: alvo de toque de 44 (48 no celular), hover e foco visíveis.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selectedIcon,
    this.selected = false,
    this.size = 24,
    this.color,
    this.filled = false,
    this.dense = false,
    this.accentWhenSelected = false,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final double size;
  final Color? color;

  /// Fundo sutil permanente (botões de ação sobre capas e cabeçalhos).
  final bool filled;
  final bool dense;

  /// Estado ligado em violeta (favoritar, embaralhar, repetir).
  final bool accentWhenSelected;

  @override
  Widget build(BuildContext context) {
    final box = dense ? 36.0 : 44.0;
    final enabled = onPressed != null;
    final Color base = color ?? (selected ? Tone.text : Tone.textDim);
    final Color fg = (selected && accentWhenSelected) ? Tone.accent : base;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        selected: selected,
        focusRadius: box,
        scale: 0.9,
        builder: (context, st) => Opacity(
          opacity: enabled ? 1 : 0.38,
          child: AnimatedContainer(
            duration: Motion.fast,
            width: box,
            height: box,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: st.hovered
                  ? Tone.white(0.1)
                  : (filled ? Tone.white(0.07) : Colors.transparent),
            ),
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.fast),
              switchInCurve: Motion.out,
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: Tween(begin: 0.7, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                selected ? (selectedIcon ?? icon) : icon,
                key: ValueKey(selected),
                size: size,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão principal de reprodução: círculo branco com ícone preto que se
/// transforma entre tocar e pausar.
class PlayButton extends StatefulWidget {
  const PlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.size = 64,
    this.loading = false,
    this.accent = false,
  });

  final bool playing;
  final bool loading;
  final VoidCallback onPressed;
  final double size;
  final bool accent;

  @override
  State<PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<PlayButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: Motion.base,
    value: widget.playing ? 1 : 0,
  );

  @override
  void didUpdateWidget(PlayButton old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) {
      if (Motion.reduced(context)) {
        _ctrl.value = widget.playing ? 1 : 0;
      } else {
        widget.playing ? _ctrl.forward() : _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final box = s < 44 ? 44.0 : s;
    return Pressable(
      onTap: widget.onPressed,
      semanticLabel: widget.playing ? 'Pausar' : 'Reproduzir',
      focusRadius: box,
      scale: 0.92,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.fast,
        width: box,
        height: box,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.accent
              ? (st.hovered ? const Color(0xFFA396FF) : Tone.accent)
              : (st.hovered ? const Color(0xFFE8E8EA) : Tone.text),
        ),
        alignment: Alignment.center,
        child: widget.loading
            ? SizedBox(
                width: s * 0.36,
                height: s * 0.36,
                child: const CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Tone.inverse,
                ),
              )
            : AnimatedIcon(
                icon: AnimatedIcons.play_pause,
                progress: CurvedAnimation(parent: _ctrl, curve: Motion.out),
                color: Tone.inverse,
                size: s * 0.5,
              ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import 'desktop_nav.dart';
import 'window_host.dart';

/// Barra de título própria (a janela não tem a nativa): marca, voltar/avançar,
/// área de arrastar e os botões da janela. No macOS os botões nativos ficam à esquerda.
class DesktopTitleBar extends StatelessWidget {
  const DesktopTitleBar({super.key});

  static const height = 44.0;

  @override
  Widget build(BuildContext context) {
    final nav = DesktopScope.of(context);
    final host = DesktopScope.hostOf(context);
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: Tone.bg,
        border: Border(bottom: BorderSide(color: Tone.lineSoft)),
      ),
      child: Row(
        children: [
          SizedBox(width: host.nativeControls ? 84 : 14),
          const LogoMark(size: 26),
          const SizedBox(width: 10),
          Text(
            'RESONANCE',
            style: Type.eyebrow.copyWith(
              color: Tone.text,
              fontSize: 11.5,
              letterSpacing: 3,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 20),
          ListenableBuilder(
            listenable: nav,
            builder: (context, _) => Row(
              children: [
                _NavArrow(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Voltar',
                  onPressed: nav.canBack ? nav.back : null,
                ),
                _NavArrow(
                  icon: Icons.arrow_forward_rounded,
                  tooltip: 'Avançar',
                  onPressed: nav.canForward ? nav.forward : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => host.startDragging(),
              onDoubleTap: host.toggleMaximize,
              child: const SizedBox.expand(),
            ),
          ),
          if (!host.nativeControls) WindowButtons(host: host),
        ],
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconAction(
    icon: icon,
    tooltip: tooltip,
    size: 18,
    dense: true,
    color: Tone.text,
    onPressed: onPressed,
  );
}

/// Minimizar, maximizar/restaurar e fechar, no formato do Windows.
class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key, required this.host});
  final WindowHost host;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: host.maximized,
      builder: (context, maxed, _) => Row(
        children: [
          _CaptionButton(
            kind: _Glyph.minimize,
            tooltip: 'Minimizar',
            onPressed: host.minimize,
          ),
          _CaptionButton(
            kind: maxed ? _Glyph.restore : _Glyph.maximize,
            tooltip: maxed ? 'Restaurar' : 'Maximizar',
            onPressed: host.toggleMaximize,
          ),
          _CaptionButton(
            kind: _Glyph.close,
            tooltip: 'Fechar',
            onPressed: host.close,
            danger: true,
          ),
        ],
      ),
    );
  }
}

enum _Glyph { minimize, maximize, restore, close }

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.kind,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
  });
  final _Glyph kind;
  final String tooltip;
  final VoidCallback onPressed;
  final bool danger;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hot = _hover && widget.danger;
    final fg = hot ? Tone.inverse : Tone.text;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            width: 48,
            height: DesktopTitleBar.height,
            color: _hover
                ? (widget.danger ? Tone.text : Tone.s3)
                : Colors.transparent,
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size(10, 10),
              painter: _GlyphPainter(widget.kind, fg),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind, this.color);
  final _Glyph kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    switch (kind) {
      case _Glyph.minimize:
        canvas.drawLine(
          Offset(0, size.height / 2),
          Offset(size.width, size.height / 2),
          p,
        );
      case _Glyph.maximize:
        canvas.drawRect(
          Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
          p,
        );
      case _Glyph.restore:
        canvas.drawRect(
          Rect.fromLTWH(0.5, 2.5, size.width - 2.5, size.height - 2.5),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 2.5)
            ..lineTo(2.5, 0.5)
            ..lineTo(size.width - 0.5, 0.5)
            ..lineTo(size.width - 0.5, size.height - 2.5)
            ..lineTo(size.width - 2.5, size.height - 2.5),
          p,
        );
      case _Glyph.close:
        canvas.drawLine(Offset.zero, Offset(size.width, size.height), p);
        canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.kind != kind || old.color != color;
}

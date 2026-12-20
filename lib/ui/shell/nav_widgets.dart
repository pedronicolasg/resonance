import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';

/// Destino da navegação principal.
class NavDest {
  const NavDest(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Paralelogramo violeta: o traço inclinado da logo, usado como marcador ativo.
class SlantMark extends StatelessWidget {
  const SlantMark({super.key, this.width = 22, this.height = 3.5});
  final double width, height;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, height), painter: _SlantPainter());
}

class _SlantPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final skew = size.height * 1.2;
    canvas.drawPath(
      Path()
        ..moveTo(skew, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width - skew, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = Tone.accent,
    );
  }

  @override
  bool shouldRepaint(_SlantPainter old) => false;
}

/// Barra de navegação inferior (celular).
class AppNavBar extends StatelessWidget {
  const AppNavBar({
    super.key,
    required this.destinations,
    required this.selected,
    required this.onSelected,
  });

  final List<NavDest> destinations;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final n = destinations.length;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Tone.bg,
          border: Border(top: BorderSide(color: Tone.lineSoft)),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: SizedBox(
            height: 62,
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      children: [
                        AnimatedPositioned(
                          duration: Motion.of(context, Motion.base),
                          curve: Motion.out,
                          top: 1,
                          left: box.maxWidth / n * (selected + 0.5) - 11,
                          child: const SlantMark(),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: Pressable(
                          onTap: () {
                            if (i != selected) HapticFeedback.selectionClick();
                            onSelected(i);
                          },
                          selected: i == selected,
                          semanticLabel: destinations[i].label,
                          scale: 0.92,
                          focusRadius: Rad.md,
                          builder: (context, st) {
                            final on = i == selected;
                            return Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSwitcher(
                                  duration: Motion.of(context, Motion.fast),
                                  child: Icon(
                                    on
                                        ? destinations[i].selectedIcon
                                        : destinations[i].icon,
                                    key: ValueKey(on),
                                    size: 24,
                                    color: on ? Tone.text : Tone.textMute,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  destinations[i].label,
                                  style: Type.eyebrow.copyWith(
                                    fontSize: 10,
                                    letterSpacing: 0.4,
                                    color: on ? Tone.text : Tone.textMute,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Trilho lateral de navegação (tablet e telas largas).
class AppNavRail extends StatelessWidget {
  const AppNavRail({
    super.key,
    required this.destinations,
    required this.selected,
    required this.onSelected,
  });

  final List<NavDest> destinations;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Container(
      width: 104,
      decoration: const BoxDecoration(
        color: Tone.bg,
        border: Border(right: BorderSide(color: Tone.lineSoft)),
      ),
      padding: EdgeInsets.only(top: pad.top + Sp.x5, left: pad.left),
      child: Column(
        children: [
          const LogoMark(size: 36),
          const SizedBox(height: Sp.x8),
          for (var i = 0; i < destinations.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
              child: Pressable(
                onTap: () => onSelected(i),
                selected: i == selected,
                semanticLabel: destinations[i].label,
                scale: 0.94,
                builder: (context, st) {
                  final on = i == selected;
                  return AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    height: 64,
                    decoration: ShapeDecoration(
                      color: on
                          ? Tone.s3
                          : (st.hovered
                                ? Tone.white(0.05)
                                : Colors.transparent),
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(Rad.md),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 6,
                          child: on
                              ? Center(
                                  child: Container(
                                    width: 3,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: Tone.accent,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                on
                                    ? destinations[i].selectedIcon
                                    : destinations[i].icon,
                                size: 24,
                                color: on ? Tone.text : Tone.textMute,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                destinations[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Type.eyebrow.copyWith(
                                  fontSize: 10,
                                  letterSpacing: 0,
                                  color: on ? Tone.text : Tone.textMute,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

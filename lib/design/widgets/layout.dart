import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tokens.dart';
import 'pressable.dart';

/// Superfície com contorno fino e cantos contínuos.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Sp.x4),
    this.radius = Rad.lg,
    this.color = Tone.s2,
    this.border = true,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color color;
  final bool border;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ? const BorderSide(color: Tone.line) : BorderSide.none,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(color: color, shape: shape),
      child: clip
          ? ClipPath(
              clipper: ShapeBorderClipper(shape: shape),
              child: Padding(padding: padding, child: child),
            )
          : Padding(padding: padding, child: child),
    );
  }
}

/// Legenda técnica em caixa alta (Geist Mono).
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color, this.accent = false});
  final String text;
  final Color? color;
  final bool accent;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Type.eyebrow.copyWith(color: accent ? Tone.accent : color),
  );
}

/// Cabeçalho grande de tela: legenda, título e ações à direita.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.actions = const [],
    this.leading,
    this.large = true,
  });

  final String title;
  final String? eyebrow;
  final List<Widget> actions;
  final Widget? leading;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: Sp.x3)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null) ...[
                Eyebrow(eyebrow!),
                const SizedBox(height: 6),
              ],
              Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: large ? Type.h1 : Type.h2,
                ),
              ),
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

/// Título de seção com ação opcional ("Ver tudo").
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: Type.h3)),
          ),
          if (action != null && onAction != null)
            Pressable(
              onTap: onAction,
              focusRadius: Rad.pill,
              scale: 0.95,
              builder: (context, st) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  action!,
                  style: Type.button.copyWith(
                    color: st.hovered ? Tone.text : Tone.textDim,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Limita a largura do conteúdo em telas muito largas e centraliza.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.max = 1180});
  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}

/// Logotipo (R). A imagem original é branca sobre preto.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'RESONANCE',
    image: true,
    child: ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRect(
          child: Transform.scale(
            scale: 2.2,
            child: Image.asset(
              'assets/logo.png',
              width: size,
              height: size,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    ),
  );
}

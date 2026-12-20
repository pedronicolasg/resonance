import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tokens.dart';

/// Estados vazios, de erro e de permissão: dizem o que houve e o que fazer.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const [],
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Reveal(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: compact ? 48 : 60,
                  height: compact ? 48 : 60,
                  decoration: ShapeDecoration(
                    color: Tone.s2,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(Rad.lg),
                      side: const BorderSide(color: Tone.line),
                    ),
                  ),
                  child: Icon(icon, size: compact ? 22 : 26, color: Tone.text),
                ),
                SizedBox(height: compact ? 14 : 20),
                Text(title, style: compact ? Type.title : Type.h2),
                const SizedBox(height: 8),
                Text(
                  message,
                  style: context.tt.bodyMedium!.copyWith(color: Tone.textDim),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Wrap(spacing: 10, runSpacing: 10, children: actions),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Entrada suave (sobe 10 px e aparece). [index] escalona itens de uma lista.
/// Sem animação quando o sistema pede para reduzir movimento.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.dy = 10,
    this.duration = Motion.slow,
  });
  final Widget child;
  final int index;
  final double dy;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    final delay = Duration(milliseconds: 36 * index.clamp(0, 10));
    final total = duration + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: Motion.out,
      ),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * dy),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Bloco cinza pulsante que ocupa o lugar do conteúdo que ainda carrega.
class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = Rad.xs,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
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
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle
                ? null
                : BorderRadius.circular(widget.radius),
            color: Color.lerp(
              Tone.s2,
              Tone.s3,
              Curves.easeInOut.transform(_ctrl.value),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista de linhas de faixa em carregamento.
class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({super.key, this.rows = 9});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando',
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, 0),
        itemCount: rows,
        itemBuilder: (context, i) => const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Skeleton(width: 48, height: 48, radius: Rad.sm),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 180, height: 14),
                    SizedBox(height: 8),
                    Skeleton(width: 110, height: 11),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../state/app_controller.dart';

/// Ícone flutuante de música com uma barra de progresso em volta, mostrado enquanto
/// algo está sendo baixado. O download roda em segundo plano e o resto do app
/// continua livre; tocar no ícone abre os detalhes (e o cancelar). Dá para
/// arrastá-lo para fora do caminho.
class DownloadIndicator extends StatefulWidget {
  const DownloadIndicator({
    super.key,
    required this.app,
    required this.onOpen,
    this.bottom = 150,
  });

  final AppController app;

  /// Abre a folha/diálogo de download.
  final VoidCallback onOpen;

  /// Distância inicial da base da tela (acima do player).
  final double bottom;

  static const size = 48.0;

  @override
  State<DownloadIndicator> createState() => _DownloadIndicatorState();
}

class _DownloadIndicatorState extends State<DownloadIndicator> {
  late double _bottom = widget.bottom;
  double _right = 14;

  @override
  Widget build(BuildContext context) {
    final manager = widget.app.downloads;
    if (manager == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        if (!manager.busy) return const SizedBox.shrink();
        final screen = MediaQuery.sizeOf(context);
        final maxRight = (screen.width - DownloadIndicator.size - 8).clamp(
          8.0,
          double.infinity,
        );
        final maxBottom = (screen.height - DownloadIndicator.size - 8).clamp(
          8.0,
          double.infinity,
        );
        final label = manager.cancelling
            ? 'Cancelando o download…'
            : 'Baixando: ${manager.statusText}';
        return Positioned(
          right: _right.clamp(8.0, maxRight),
          bottom: _bottom.clamp(8.0, maxBottom),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => setState(() {
              _right = (_right - d.delta.dx).clamp(8.0, maxRight);
              _bottom = (_bottom - d.delta.dy).clamp(8.0, maxBottom);
            }),
            child: Semantics(
              button: true,
              label: label,
              child: Tooltip(
                message: label,
                child: Pressable(
                  onTap: widget.onOpen,
                  scale: 0.94,
                  focusRadius: DownloadIndicator.size / 2,
                  builder: (context, st) => _Ring(
                    progress: manager.cancelling ? null : manager.progress,
                    hovered: st.hovered,
                    count: manager.total > 1
                        ? '${manager.item}/${manager.total}'
                        : null,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.progress, required this.hovered, this.count});
  final double? progress;
  final bool hovered;
  final String? count;

  @override
  Widget build(BuildContext context) {
    const size = DownloadIndicator.size;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hovered ? Tone.s3 : Tone.s2,
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size - 4,
                height: size - 4,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: Tone.accent,
                  backgroundColor: Tone.white(0.12),
                ),
              ),
              const Icon(Icons.music_note_rounded, size: 22, color: Tone.text),
            ],
          ),
        ),
        if (count != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(count!, style: Type.mono.copyWith(fontSize: 11)),
          ),
      ],
    );
  }
}

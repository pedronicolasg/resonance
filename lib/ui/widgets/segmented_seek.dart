import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';

/// Barra de progresso padrão (slider contínuo) em preto e branco.
/// Arraste ou toque para buscar a posição.
class SegmentedSeek extends StatefulWidget {
  const SegmentedSeek({
    super.key,
    required this.duration,
    required this.positionStream,
    required this.onSeek,
  });
  final Duration duration;
  final Stream<Duration> positionStream;
  final ValueChanged<Duration> onSeek;

  @override
  State<SegmentedSeek> createState() => _SegmentedSeekState();
}

class _SegmentedSeekState extends State<SegmentedSeek> {
  double? _drag; // 0..1 enquanto o dedo está na barra

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final total = widget.duration.inMilliseconds;
    return StreamBuilder<Duration>(
      stream: widget.positionStream,
      builder: (context, snap) {
        final pos = snap.data?.inMilliseconds ?? 0;
        final frac =
            _drag ?? (total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0));
        final shown = Duration(milliseconds: (total * frac).round());
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: c.text,
                inactiveTrackColor: c.outline,
                thumbColor: c.text,
                overlayColor: c.text.withValues(alpha: 0.12),
                trackShape: const RectangularSliderTrackShape(),
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 7,
                  elevation: 0,
                  pressedElevation: 0,
                ),
              ),
              child: Slider(
                semanticFormatterCallback: (v) =>
                    '${formatDuration(Duration(milliseconds: (total * v).round()))} de ${formatDuration(widget.duration)}',
                value: frac,
                onChanged: total <= 0 ? null : (v) => setState(() => _drag = v),
                onChangeEnd: total <= 0
                    ? null
                    : (v) {
                        widget.onSeek(
                          Duration(milliseconds: (total * v).round()),
                        );
                        setState(() => _drag = null);
                      },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatDuration(shown), style: context.tt.labelMedium),
                  Text(
                    formatDuration(widget.duration),
                    style: context.tt.labelMedium,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

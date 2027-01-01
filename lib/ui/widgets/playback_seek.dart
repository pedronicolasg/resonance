import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../design/design.dart';
import 'cover_tint.dart';

/// O trecho do loop como frações da faixa, para a [SeekBar].
(double, double)? loopRange(LoopRegion? loop, Duration total) =>
    loop == null || total <= Duration.zero
    ? null
    : (
        loop.start.inMilliseconds / total.inMilliseconds,
        loop.end.inMilliseconds / total.inMilliseconds,
      );

/// Barra de progresso do player expandido: posição, duração e busca por toque,
/// arraste ou teclado.
class PlaybackSeek extends StatefulWidget {
  const PlaybackSeek({
    super.key,
    required this.duration,
    required this.positionStream,
    required this.onSeek,
    this.enabled = true,
    this.loop,
  });
  final Duration duration;
  final Stream<Duration> positionStream;
  final ValueChanged<Duration> onSeek;
  final bool enabled;

  /// Trecho em repetição, para aparecer na barra.
  final LoopRegion? loop;

  @override
  State<PlaybackSeek> createState() => _PlaybackSeekState();
}

class _PlaybackSeekState extends State<PlaybackSeek> {
  double? _drag; // 0..1 enquanto o dedo está na barra

  @override
  Widget build(BuildContext context) {
    final total = widget.duration.inMilliseconds;
    final can = widget.enabled && total > 0;
    return StreamBuilder<Duration>(
      stream: widget.positionStream,
      builder: (context, snap) {
        final pos = snap.data?.inMilliseconds ?? 0;
        final frac =
            _drag ?? (total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0));
        final shown = Duration(milliseconds: (total * frac).round());
        return Column(
          children: [
            SeekBar(
              value: frac,
              enabled: can,
              range: loopRange(widget.loop, widget.duration),
              height: 28,
              activeColor: CoverAccent.maybeOf(context) ?? Tone.accent,
              semanticLabel: 'Progresso da música',
              semanticValue:
                  '${formatDuration(shown)} de ${formatDuration(widget.duration)}',
              onChanged: (v) => setState(() => _drag = v),
              onChangeEnd: (v) {
                widget.onSeek(Duration(milliseconds: (total * v).round()));
                setState(() => _drag = null);
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDuration(can ? shown : Duration.zero),
                  style: Type.mono.copyWith(
                    color: _drag != null ? Tone.text : Tone.textDim,
                  ),
                ),
                Text(
                  formatDuration(can ? widget.duration : Duration.zero),
                  style: Type.mono,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

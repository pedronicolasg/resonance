import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../shell/nav_widgets.dart';

/// Botão ligável (aleatório, repetir): ligado = violeta com o traço inclinado.
class ToggleAction extends StatelessWidget {
  const ToggleAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.on,
    required this.onPressed,
    this.dense = false,
    this.size = 24,
  });
  final IconData icon;
  final String tooltip;
  final bool on;
  final VoidCallback? onPressed;
  final bool dense;
  final double size;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      IconAction(
        icon: icon,
        tooltip: tooltip,
        selected: on,
        accentWhenSelected: true,
        dense: dense,
        size: size,
        onPressed: onPressed,
      ),
      Positioned(
        bottom: 3,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: Motion.of(context, Motion.fast),
            child: const SlantMark(width: 12, height: 2.5),
          ),
        ),
      ),
    ],
  );
}

class ShuffleButton extends StatelessWidget {
  const ShuffleButton({super.key, this.dense = false});
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snap) {
        final shuffle =
            (snap.data?.shuffleMode ?? AudioServiceShuffleMode.none) !=
            AudioServiceShuffleMode.none;
        return ToggleAction(
          dense: dense,
          icon: Icons.shuffle_rounded,
          tooltip: shuffle ? 'Desativar aleatório' : 'Ativar aleatório',
          on: shuffle,
          onPressed: () => handler.setShuffleMode(
            shuffle
                ? AudioServiceShuffleMode.none
                : AudioServiceShuffleMode.all,
          ),
        );
      },
    );
  }
}

class RepeatButton extends StatelessWidget {
  const RepeatButton({super.key, this.dense = false});
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snap) {
        final repeat = snap.data?.repeatMode ?? AudioServiceRepeatMode.none;
        return ToggleAction(
          dense: dense,
          icon: repeat == AudioServiceRepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          tooltip: switch (repeat) {
            AudioServiceRepeatMode.none => 'Repetir fila',
            AudioServiceRepeatMode.one => 'Desativar repetição',
            _ => 'Repetir esta música',
          },
          on: repeat != AudioServiceRepeatMode.none,
          onPressed: () => handler.setRepeatMode(switch (repeat) {
            AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
            AudioServiceRepeatMode.all ||
            AudioServiceRepeatMode.group => AudioServiceRepeatMode.one,
            AudioServiceRepeatMode.one => AudioServiceRepeatMode.none,
          }),
        );
      },
    );
  }
}

/// Coração de favoritar, violeta quando ligado, com um pulso curto ao ligar.
class FavoriteButton extends StatefulWidget {
  const FavoriteButton({super.key, required this.track, this.dense = false});
  final Track? track;
  final bool dense;

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  int _pulse = 0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final t = widget.track;
        final fav = t != null && app.isFavorite(t);
        return TweenAnimationBuilder<double>(
          key: ValueKey(_pulse),
          tween: Tween(begin: _pulse == 0 ? 1.0 : 1.3, end: 1.0),
          duration: Motion.of(context, Motion.slow),
          curve: Curves.elasticOut,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: IconAction(
            dense: widget.dense,
            icon: Icons.favorite_border_rounded,
            selectedIcon: Icons.favorite_rounded,
            selected: fav,
            accentWhenSelected: true,
            tooltip: fav ? 'Remover dos favoritos' : 'Favoritar',
            onPressed: t == null
                ? null
                : () {
                    if (!fav) {
                      HapticFeedback.lightImpact();
                      setState(() => _pulse++);
                    }
                    app.toggleFavorite(t);
                  },
          ),
        );
      },
    );
  }
}

/// Anterior, tocar/pausar e próxima.
class TransportRow extends StatelessWidget {
  const TransportRow({
    super.key,
    this.playSize = 72,
    this.skipSize = 36,
    this.gap = 20,
    this.showShuffleRepeat = true,
    this.dense = false,
  });
  final double playSize;
  final double skipSize;
  final double gap;
  final bool showShuffleRepeat;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snap) {
        final s = snap.data;
        final has = handler.currentTrack != null;
        final playing = s?.playing ?? false;
        final loading = s?.processingState == AudioProcessingState.loading;
        // Em telas muito estreitas os botões encolhem juntos em vez de estourar.
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (showShuffleRepeat) ShuffleButton(dense: dense),
              if (showShuffleRepeat) SizedBox(width: gap * 0.4),
              IconAction(
                dense: dense,
                tooltip: 'Anterior',
                size: skipSize,
                color: Tone.text,
                icon: Icons.skip_previous_rounded,
                onPressed: has ? handler.skipToPrevious : null,
              ),
              SizedBox(width: gap * 0.6),
              PlayButton(
                size: playSize,
                playing: playing,
                loading: loading,
                onPressed: !has
                    ? () {}
                    : (playing ? handler.pause : handler.play),
              ),
              SizedBox(width: gap * 0.6),
              IconAction(
                dense: dense,
                tooltip: 'Próxima',
                size: skipSize,
                color: Tone.text,
                icon: Icons.skip_next_rounded,
                onPressed: has ? handler.skipToNext : null,
              ),
              if (showShuffleRepeat) SizedBox(width: gap * 0.4),
              if (showShuffleRepeat) RepeatButton(dense: dense),
            ],
          ),
        );
      },
    );
  }
}

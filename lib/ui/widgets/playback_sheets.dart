import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/track.dart';
import '../../player/resonance_handler.dart';
import '../../state/app_scope.dart';
import 'common.dart';
import 'track_sheets.dart';

String formatSpeed(double v) {
  final s = v.toStringAsFixed(2);
  final trimmed = s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  return '${trimmed.endsWith('.0') ? trimmed.substring(0, trimmed.length - 2) : trimmed}×';
}

/// Tempo restante do timer de sono, atualizado a cada segundo.
class SleepCountdown extends StatefulWidget {
  const SleepCountdown({super.key, required this.state, this.style});
  final SleepState state;
  final TextStyle? style;

  @override
  State<SleepCountdown> createState() => _SleepCountdownState();
}

class _SleepCountdownState extends State<SleepCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.state.endsAt;
    if (end == null) return Text('Fim da faixa', style: widget.style);
    var left = end.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    return Text(formatDuration(left), style: widget.style);
  }
}

/// Timer de sono: parar em 15, 30 ou 60 min, ou ao fim da faixa.
Future<void> showSleepTimerSheet(BuildContext context) {
  final handler = AppScope.of(context).handler;
  return showAdaptiveSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: ValueListenableBuilder<SleepState>(
        valueListenable: handler.sleep,
        builder: (context, state, _) {
          Widget option(
            String label,
            VoidCallback onTap, {
            IconData icon = Icons.bedtime_outlined,
          }) => ListTile(
            leading: Icon(icon),
            title: Text(label),
            minTileHeight: 52,
            onTap: () {
              Navigator.of(sheet).pop();
              onTap();
            },
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Timer de sono', style: context.tt.titleLarge),
              ),
              if (state.active)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Text('A música para em ', style: context.tt.bodyMedium),
                      SleepCountdown(
                        state: state,
                        style: context.tt.titleMedium,
                      ),
                    ],
                  ),
                ),
              option(
                '15 minutos',
                () => handler.startSleepTimer(const Duration(minutes: 15)),
              ),
              option(
                '30 minutos',
                () => handler.startSleepTimer(const Duration(minutes: 30)),
              ),
              option(
                '1 hora',
                () => handler.startSleepTimer(const Duration(hours: 1)),
              ),
              option(
                'Ao fim desta faixa',
                handler.sleepAtTrackEnd,
                icon: Icons.music_note_outlined,
              ),
              if (state.active)
                option(
                  'Desativar timer',
                  handler.cancelSleepTimer,
                  icon: Icons.timer_off_outlined,
                ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    ),
  );
}

/// Velocidade de reprodução (0,5× a 2×), útil para podcasts e audiolivros.
Future<void> showSpeedSheet(BuildContext context) {
  final app = AppScope.of(context);
  return showAdaptiveSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final v = app.speed;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Velocidade', style: context.tt.titleLarge),
                    ),
                    Text(formatSpeed(v), style: context.tt.headlineSmall),
                  ],
                ),
                Slider(
                  min: 0.5,
                  max: 2.0,
                  divisions: 30,
                  value: v.clamp(0.5, 2.0),
                  label: formatSpeed(v),
                  semanticFormatterCallback: formatSpeed,
                  onChanged: app.setSpeed,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in const [0.75, 1.0, 1.25, 1.5, 2.0])
                      ChoiceChip(
                        label: Text(formatSpeed(s)),
                        selected: (v - s).abs() < 0.01,
                        showCheckmark: false,
                        onSelected: (_) => app.setSpeed(s),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Editor de letra: colar texto (simples ou LRC sincronizado) ou importar um .lrc/.txt.
Future<void> showLyricsEditor(BuildContext context, Track track) {
  final app = AppScope.of(context);
  final ctrl = TextEditingController(text: app.lyricsText(track.key) ?? '');
  return showAdaptiveSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(sheet).bottom + 16,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Letra de ${track.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sheet.tt.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Cole o texto ou um arquivo .lrc (com tempos, ex.: [01:23.45]) para a letra acompanhar a música.',
              style: sheet.tt.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              minLines: 6,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(hintText: 'Letra da música'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: () async {
                    await app.setLyrics(track.key, ctrl.text);
                    if (sheet.mounted) Navigator.of(sheet).pop();
                  },
                  child: const Text('Salvar'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await app.importLyrics(track.key);
                    if (!sheet.mounted) return;
                    if (ok) {
                      Navigator.of(sheet).pop();
                    } else {
                      showMessage(sheet, 'Nenhum arquivo de letra escolhido.');
                    }
                  },
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Importar .lrc'),
                ),
                if (app.lyricsText(track.key) != null)
                  TextButton(
                    onPressed: () async {
                      await app.setLyrics(track.key, '');
                      if (sheet.mounted) Navigator.of(sheet).pop();
                    },
                    child: const Text('Remover letra'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

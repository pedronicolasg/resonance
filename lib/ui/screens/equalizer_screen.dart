import 'package:material_ui/material_ui.dart';

import '../../core/eq_presets.dart';
import '../../design/design.dart';
import '../../player/player_engine.dart';
import '../../state/app_scope.dart';
import '../widgets/detail_bar.dart';
import '../widgets/settings_parts.dart';

void openEqualizer(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const EqualizerScreen()));
}

/// Equalizador de bandas com presets e reforço de volume.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  Future<EqualizerInfo?>? _info;
  List<double>? _drag; // ganhos enquanto o dedo está num controle
  double? _dragLoud;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _info ??= AppScope.of(context).handler.equalizerInfo();
  }

  void _retry() =>
      setState(() => _info = AppScope.of(context).handler.equalizerInfo());

  List<double> _gainsFor(List<double> saved, int bands) => [
    for (var i = 0; i < bands; i++) i < saved.length ? saved[i] : 0.0,
  ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: detailBar(context, title: 'Equalizador'),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final fx = app.fx;
          return ContentWidth(
            max: 760,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Sp.x5, Sp.x2, Sp.x5, Sp.x8),
              children: [
                Panel(
                  padding: EdgeInsets.zero,
                  clip: true,
                  child: SettingSwitch(
                    title: 'Ativar equalizador',
                    subtitle:
                        'Ajusta graves, médios e agudos de todas as músicas.',
                    value: fx.eqEnabled,
                    onChanged: (v) => app.setAudioFx(fx.copyWith(eqEnabled: v)),
                  ),
                ),
                const SizedBox(height: Sp.x4),
                FutureBuilder<EqualizerInfo?>(
                  future: _info,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: Sp.x8),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final info = snap.data;
                    if (info == null) {
                      return StateMessage(
                        compact: true,
                        icon: Icons.equalizer_rounded,
                        title: 'Equalizador indisponível',
                        message:
                            'O equalizador fica disponível depois que uma música é carregada. '
                            'Escolha uma música, volte aqui e toque em tentar de novo.',
                        actions: [
                          AppButton(
                            label: 'Tentar de novo',
                            style: AppButtonStyle.outline,
                            compact: true,
                            onPressed: _retry,
                          ),
                        ],
                      );
                    }
                    final bands = info.frequencies.length;
                    final gains = _drag ?? _gainsFor(fx.gains, bands);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in eqPresets)
                              FilterPill(
                                label: p.label,
                                selected: fx.preset == p.id,
                                onChanged: (_) => app.setAudioFx(
                                  fx.copyWith(
                                    preset: p.id,
                                    gains: expandPreset(
                                      p.shape,
                                      bands,
                                      min: info.minDb,
                                      max: info.maxDb,
                                    ),
                                  ),
                                ),
                              ),
                            if (fx.preset == 'custom')
                              FilterPill(
                                label: 'Personalizado',
                                selected: true,
                                onChanged: (_) {},
                              ),
                          ],
                        ),
                        const SizedBox(height: Sp.x4),
                        Panel(
                          padding: const EdgeInsets.fromLTRB(
                            Sp.x2,
                            Sp.x4,
                            Sp.x2,
                            Sp.x3,
                          ),
                          child: SizedBox(
                            height: 236,
                            child: Row(
                              children: [
                                for (var i = 0; i < bands; i++)
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text(
                                          '${gains[i] > 0 ? '+' : ''}${gains[i].toStringAsFixed(0)}',
                                          style: Type.mono.copyWith(
                                            color: gains[i] == 0
                                                ? Tone.textDim
                                                : Tone.accent,
                                          ),
                                        ),
                                        Expanded(
                                          child: RotatedBox(
                                            quarterTurns: 3,
                                            child: Slider(
                                              min: info.minDb,
                                              max: info.maxDb,
                                              value: gains[i].clamp(
                                                info.minDb,
                                                info.maxDb,
                                              ),
                                              onChanged: fx.eqEnabled
                                                  ? (v) => setState(
                                                      () =>
                                                          _drag = List.of(gains)
                                                            ..[i] = v,
                                                    )
                                                  : null,
                                              onChangeEnd: (v) {
                                                final next = List.of(gains)
                                                  ..[i] = v;
                                                setState(() => _drag = null);
                                                app.setAudioFx(
                                                  fx.copyWith(
                                                    preset: 'custom',
                                                    gains: next,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatHz(info.frequencies[i]),
                                          style: Type.eyebrow,
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: Sp.x6),
                Panel(
                  padding: EdgeInsets.zero,
                  clip: true,
                  child: SettingSlider(
                    title: 'Reforço de volume',
                    subtitle: 'Aumenta o volume de todas as músicas. Valores altos podem distorcer o som.',
                    label: (_dragLoud ?? fx.loudnessDb) == 0
                        ? 'Desligado'
                        : '+${(_dragLoud ?? fx.loudnessDb).round()} dB',
                    min: 0,
                    max: 12,
                    divisions: 12,
                    value: (_dragLoud ?? fx.loudnessDb).clamp(0, 12),
                    onChanged: (v) => setState(() => _dragLoud = v),
                    onChangeEnd: (v) {
                      setState(() => _dragLoud = null);
                      app.setAudioFx(fx.copyWith(loudnessDb: v));
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

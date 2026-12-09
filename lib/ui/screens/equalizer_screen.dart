import 'package:material_ui/material_ui.dart';

import '../../core/eq_presets.dart';
import '../../core/theme.dart';
import '../../player/player_engine.dart';
import '../../state/app_scope.dart';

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
    final c = context.rt;
    return Scaffold(
      appBar: AppBar(title: const Text('Equalizador')),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final fx = app.fx;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ativar equalizador'),
                subtitle: const Text(
                  'Ajusta graves, médios e agudos de todas as músicas.',
                ),
                value: fx.eqEnabled,
                onChanged: (v) => app.setAudioFx(fx.copyWith(eqEnabled: v)),
              ),
              const SizedBox(height: 8),
              FutureBuilder<EqualizerInfo?>(
                future: _info,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final info = snap.data;
                  if (info == null) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'O equalizador fica disponível depois que uma música é carregada. '
                            'Escolha uma música, volte aqui e toque em tentar de novo.',
                            style: context.tt.bodyMedium!.copyWith(
                              color: c.textDim,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _retry,
                            child: const Text('Tentar de novo'),
                          ),
                        ],
                      ),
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
                            ChoiceChip(
                              label: Text(p.label),
                              selected: fx.preset == p.id,
                              showCheckmark: false,
                              onSelected: (_) => app.setAudioFx(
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
                            const ChoiceChip(
                              label: Text('Personalizado'),
                              selected: true,
                              showCheckmark: false,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 236,
                        child: Row(
                          children: [
                            for (var i = 0; i < bands; i++)
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      '${gains[i] > 0 ? '+' : ''}${gains[i].toStringAsFixed(0)}',
                                      style: context.tt.labelMedium,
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
                                      style: context.tt.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              Text('Reforço de volume', style: context.tt.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Aumenta o volume de todas as músicas. Valores altos podem distorcer o som.',
                style: context.tt.bodySmall,
              ),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      min: 0,
                      max: 12,
                      divisions: 12,
                      value: (_dragLoud ?? fx.loudnessDb).clamp(0, 12),
                      label: (_dragLoud ?? fx.loudnessDb) == 0
                          ? 'Desligado'
                          : '+${(_dragLoud ?? fx.loudnessDb).round()} dB',
                      onChanged: (v) => setState(() => _dragLoud = v),
                      onChangeEnd: (v) {
                        setState(() => _dragLoud = null);
                        app.setAudioFx(fx.copyWith(loudnessDb: v));
                      },
                    ),
                  ),
                  SizedBox(
                    width: 72,
                    child: Text(
                      (_dragLoud ?? fx.loudnessDb) == 0
                          ? 'Desligado'
                          : '+${(_dragLoud ?? fx.loudnessDb).round()} dB',
                      textAlign: TextAlign.end,
                      style: context.tt.labelMedium,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Presets do equalizador. Cada um é uma curva de 5 pontos (graves → agudos), em dB,
/// ajustada ao número de bandas do aparelho.
class EqPreset {
  const EqPreset(this.id, this.label, this.shape);
  final String id;
  final String label;
  final List<double> shape;
}

const eqPresets = <EqPreset>[
  EqPreset('flat', 'Normal', [0, 0, 0, 0, 0]),
  EqPreset('bass', 'Graves', [6, 4, 1, 0, 0]),
  EqPreset('rock', 'Rock', [5, 3, -2, 3, 5]),
  EqPreset('pop', 'Pop', [-1, 2, 4, 2, -1]),
  EqPreset('vocal', 'Vocal', [-2, 0, 4, 3, -1]),
  EqPreset('treble', 'Agudos', [0, 0, 1, 4, 6]),
  EqPreset('electronic', 'Eletrônica', [5, 3, 0, 2, 4]),
  EqPreset('classical', 'Clássica', [3, 2, -1, 2, 4]),
];

EqPreset? presetById(String id) {
  for (final p in eqPresets) {
    if (p.id == id) return p;
  }
  return null;
}

/// Distribui a curva do preset em [bands] bandas (interpolação linear), limitada a [min,max] dB.
List<double> expandPreset(
  List<double> shape,
  int bands, {
  double min = -12,
  double max = 12,
}) {
  if (bands <= 0) return const [];
  if (bands == 1) return [shape[shape.length ~/ 2].clamp(min, max).toDouble()];
  return [
    for (var i = 0; i < bands; i++)
      _sample(
        shape,
        i / (bands - 1) * (shape.length - 1),
      ).clamp(min, max).toDouble(),
  ];
}

double _sample(List<double> shape, double pos) {
  final lo = pos.floor();
  final hi = pos.ceil();
  return shape[lo] + (shape[hi] - shape[lo]) * (pos - lo);
}

String formatHz(double hz) => hz >= 1000
    ? '${(hz / 1000).toStringAsFixed(hz >= 10000 ? 0 : 1)} kHz'
    : '${hz.round()} Hz';

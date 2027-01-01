/// Regras do Loop Bubble (repetir só um trecho da música): o estado da bolha
/// ligada e o volume de cada instante da transição. Nada aqui faz E/S.
library;

import 'dart:math' as math;

import '../data/models.dart';

/// Silêncio entre uma volta e outra em [LoopTransition.pause].
const loopRestTime = Duration(seconds: 1);

/// Volume mais baixo de [LoopTransition.dip].
const _dipFloor = 0.25;

/// A bolha ligada: em qual faixa, qual trecho e quantas voltas já deu.
class ActiveLoop {
  const ActiveLoop({required this.key, required this.region, this.laps = 0});

  /// `Track.key` da faixa.
  final String key;
  final LoopRegion region;
  final int laps;

  ActiveLoop lap() => ActiveLoop(key: key, region: region, laps: laps + 1);
}

/// Volume (0 a 1) em [position]: abaixa perto do fim do trecho e, depois da
/// primeira volta ([lapped]), sobe de novo no começo.
double loopGain(LoopRegion r, Duration position, {required bool lapped}) {
  if (r.transition == LoopTransition.none) return 1;
  final wanted = r.transition == LoopTransition.pause
      ? const Duration(milliseconds: 300)
      : r.fade;
  final ramp = math.min(wanted.inMilliseconds, r.length.inMilliseconds ~/ 2);
  if (ramp <= 0) return 1;

  var level = (r.end - position).inMilliseconds / ramp;
  final since = (position - r.start).inMilliseconds;
  // A busca pode cair um pouco antes do começo; bem antes é a introdução.
  if (lapped && since > -500) level = math.min(level, since / ramp);
  level = level.clamp(0.0, 1.0);

  final floor = r.transition == LoopTransition.dip ? _dipFloor : 0.0;
  return floor + (1 - floor) * level;
}

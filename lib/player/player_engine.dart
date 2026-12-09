import '../data/models.dart';

enum EngineProcessing { idle, loading, buffering, ready, completed }

class EngineState {
  const EngineState({
    this.playing = false,
    this.processing = EngineProcessing.idle,
    this.position = Duration.zero,
    this.buffered = Duration.zero,
  });
  final bool playing;
  final EngineProcessing processing;
  final Duration position;
  final Duration buffered;
}

class PlayerLoadException implements Exception {
  const PlayerLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Faixas de frequência do equalizador do aparelho.
class EqualizerInfo {
  const EqualizerInfo({
    required this.minDb,
    required this.maxDb,
    required this.frequencies,
  });
  final double minDb;
  final double maxDb;

  /// Frequência central de cada banda, em Hz.
  final List<double> frequencies;
}

/// Abstração mínima do decodificador, para o handler ser testável sem plugin nativo.
abstract class PlayerEngine {
  Stream<EngineState> get states;
  EngineState get state;
  Stream<Duration> get positionStream;

  /// Carrega a faixa (não inicia). Lança [PlayerLoadException] se não decodificar.
  Future<void> load(String uri, {Duration position = Duration.zero});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> dispose();

  /// Velocidade de reprodução (0.5 a 2.0).
  double get speed;
  Future<void> setSpeed(double speed);

  /// Volume geral de 0.0 a 1.0 (no desktop; no Android vale o volume do aparelho).
  double get volume;
  Future<void> setVolume(double volume);

  /// Prepara a próxima faixa para uma transição sem pausa (gapless) ou com
  /// crossfade. `null` cancela. Quando o motor passa sozinho para ela, emite em [advanced].
  Future<void> prepareNext(String? uri);
  Stream<void> get advanced;

  /// Emite quando a faixa preparada falhou logo depois de a transição acontecer.
  Stream<void> get advanceFailed;

  /// Duração do crossfade. Zero = apenas gapless.
  Duration get crossfade;
  set crossfade(Duration value);

  /// Aplica equalizador e reforço de volume (ignorado onde não houver suporte).
  Future<void> applyEffects(AudioFx fx);

  /// Bandas do equalizador, ou null se indisponível (ex.: nada carregado ainda).
  Future<EqualizerInfo?> equalizerInfo();
}

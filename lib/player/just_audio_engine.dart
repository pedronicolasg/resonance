import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:just_audio/just_audio.dart';

import '../data/models.dart';
import 'player_engine.dart';

/// Um player com seus efeitos. Cada player precisa dos próprios efeitos
/// (o just_audio não deixa um efeito em dois players), por isso o crossfade
/// cria um novo [_Slot] a cada transição.
class _Slot {
  _Slot._(this.player, this.eq, this.loudness);

  factory _Slot.create() {
    if (!kIsWeb && Platform.isAndroid) {
      final eq = AndroidEqualizer();
      final loud = AndroidLoudnessEnhancer();
      return _Slot._(
        AudioPlayer(
          audioPipeline: AudioPipeline(androidAudioEffects: [eq, loud]),
        ),
        eq,
        loud,
      );
    }
    return _Slot._(AudioPlayer(), null, null);
  }

  final AudioPlayer player;
  final AndroidEqualizer? eq;
  final AndroidLoudnessEnhancer? loudness;

  /// A playlist interna tem [próxima] no índice 1 (gapless).
  bool hasQueuedNext = false;
}

class JustAudioEngine implements PlayerEngine {
  JustAudioEngine() {
    _slot = _Slot.create();
    _bind(_slot);
  }

  late _Slot _slot;
  _Slot? _fadeSlot;
  Timer? _fadeTimer;
  int _fadeToken = 0;
  bool _starting = false;

  final List<StreamSubscription<dynamic>> _subs = [];
  final _controller = StreamController<EngineState>.broadcast();
  final _positions = StreamController<Duration>.broadcast();
  final _advanced = StreamController<void>.broadcast();
  final _advanceFailed = StreamController<void>.broadcast();

  Future<void> _chain = Future<void>.value();
  int _gen = 0; // sobe a cada load: preparações antigas são descartadas
  String? _nextUri;
  double _speed = 1.0;
  Duration _crossfade = Duration.zero;
  AudioFx _fx = const AudioFx();
  DateTime? _advancedAt;

  void _bind(_Slot slot) {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    final p = slot.player;
    _subs.addAll([
      p.playbackEventStream.listen((_) => _emit(), onError: _onPlayerError),
      p.playingStream.listen((_) => _emit()),
      p.positionStream.listen(_onPosition),
      p.currentIndexStream.listen((i) => _onIndex(slot, i)),
    ]);
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(state);
  }

  void _onPlayerError(Object error, StackTrace stack) {
    final at = _advancedAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 3)) {
      _advancedAt = null;
      _advanceFailed.add(null);
    }
  }

  void _onIndex(_Slot slot, int? index) {
    if (slot != _slot || index != 1 || !slot.hasQueuedNext) return;
    slot.hasQueuedNext = false;
    _advancedAt = DateTime.now();
    _nextUri = null;
    _chain = _chain.then((_) async {
      try {
        await slot.player.removeAudioSourceAt(0);
      } catch (_) {}
    });
    _advanced.add(null);
  }

  void _onPosition(Duration p) {
    if (!_positions.isClosed) _positions.add(p);
    if (_crossfade == Duration.zero ||
        _nextUri == null ||
        _fadeSlot != null ||
        _starting) {
      return;
    }
    final player = _slot.player;
    final d = player.duration;
    if (d != null &&
        player.playing &&
        d > _crossfade * 3 &&
        d - p <= _crossfade) {
      unawaited(_startCrossfade());
    }
  }

  // ------------------------------------------------------------ estado

  @override
  Stream<EngineState> get states => _controller.stream;

  @override
  Stream<Duration> get positionStream async* {
    yield _slot.player.position;
    yield* _positions.stream;
  }

  @override
  Stream<void> get advanced => _advanced.stream;

  @override
  Stream<void> get advanceFailed => _advanceFailed.stream;

  @override
  EngineState get state {
    final p = _slot.player;
    return EngineState(
      playing: p.playing,
      processing: switch (p.processingState) {
        ProcessingState.idle => EngineProcessing.idle,
        ProcessingState.loading => EngineProcessing.loading,
        ProcessingState.buffering => EngineProcessing.buffering,
        ProcessingState.ready => EngineProcessing.ready,
        ProcessingState.completed => EngineProcessing.completed,
      },
      position: p.position,
      buffered: p.bufferedPosition,
    );
  }

  // ----------------------------------------------------------- comandos

  @override
  Future<void> load(String uri, {Duration position = Duration.zero}) async {
    _cancelCrossfade();
    _gen++;
    final slot = _slot;
    slot.hasQueuedNext = false;
    _nextUri = null;
    try {
      await slot.player.setAudioSource(
        AudioSource.uri(Uri.parse(uri)),
        initialPosition: position == Duration.zero ? null : position,
      );
    } on PlayerInterruptedException {
      // Carga substituída por outra; o handler ignora via token.
      return;
    } on PlayerException catch (e) {
      throw PlayerLoadException(e.message ?? 'Erro de reprodução');
    } catch (e) {
      throw PlayerLoadException('$e');
    }
    if (_speed != 1.0) unawaited(slot.player.setSpeed(_speed));
    unawaited(_applyEffectsTo(slot));
  }

  @override
  Future<void> play() async {
    // O Future de play() só conclui ao fim da faixa; não aguardar.
    unawaited(_slot.player.play());
    final fade = _fadeSlot;
    if (fade != null) unawaited(fade.player.play());
  }

  @override
  Future<void> pause() async {
    await _slot.player.pause();
    await _fadeSlot?.player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    _cancelCrossfade();
    await _slot.player.seek(position);
  }

  @override
  Future<void> stop() async {
    _cancelCrossfade();
    _gen++;
    _slot.hasQueuedNext = false;
    _nextUri = null;
    await _slot.player.stop();
  }

  // ------------------------------------------------------------ velocidade

  @override
  double get speed => _speed;

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed.clamp(0.5, 2.0);
    await _slot.player.setSpeed(_speed);
    await _fadeSlot?.player.setSpeed(_speed);
  }

  // ---------------------------------------------------------------- volume

  double _volume = 1.0;

  @override
  double get volume => _volume;

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    if (_fadeSlot == null) await _slot.player.setVolume(_volume);
  }

  // ------------------------------------------------- gapless e crossfade

  @override
  Duration get crossfade => _crossfade;

  @override
  set crossfade(Duration value) => _crossfade = value;

  @override
  Future<void> prepareNext(String? uri) {
    _nextUri = uri;
    final slot = _slot;
    final gen = _gen;
    _chain = _chain.then((_) async {
      if (slot != _slot || gen != _gen) return;
      try {
        if (slot.hasQueuedNext) {
          slot.hasQueuedNext = false;
          await slot.player.removeAudioSourceAt(1);
        }
        // Com crossfade a próxima entra por um segundo player, não pela playlist.
        if (uri != null &&
            _crossfade == Duration.zero &&
            slot.player.processingState != ProcessingState.idle) {
          await slot.player.addAudioSource(AudioSource.uri(Uri.parse(uri)));
          slot.hasQueuedNext = true;
        }
      } catch (_) {
        slot.hasQueuedNext = false;
      }
    });
    return _chain;
  }

  Future<void> _startCrossfade() async {
    final uri = _nextUri;
    if (uri == null) return;
    _starting = true;
    final token = ++_fadeToken;
    final old = _slot;
    final next = _Slot.create();
    try {
      await next.player.setAudioSource(AudioSource.uri(Uri.parse(uri)));
      if (token != _fadeToken) {
        unawaited(next.player.dispose());
        return;
      }
      await next.player.setVolume(0);
      if (_speed != 1.0) await next.player.setSpeed(_speed);
      unawaited(_applyEffectsTo(next));
      unawaited(next.player.play());
    } catch (_) {
      _nextUri = null; // desiste; o fim natural da faixa segue o fluxo normal
      unawaited(next.player.dispose());
      return;
    } finally {
      _starting = false;
    }
    _fadeSlot = next;
    final total = _crossfade.inMilliseconds;
    var elapsed = 0;
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!old.player.playing) return; // em pausa, a rampa espera
      elapsed += 100;
      final f = (elapsed / total).clamp(0.0, 1.0);
      unawaited(old.player.setVolume((1 - f) * _volume));
      unawaited(next.player.setVolume(f * _volume));
      if (f >= 1.0) {
        t.cancel();
        _finishCrossfade(old, next);
      }
    });
  }

  void _finishCrossfade(_Slot old, _Slot next) {
    _fadeTimer = null;
    _fadeSlot = null;
    _slot = next;
    _bind(next);
    _nextUri = null;
    _advancedAt = DateTime.now();
    final oldPlayer = old.player;
    unawaited(() async {
      try {
        await oldPlayer.stop();
        await oldPlayer.dispose();
      } catch (_) {}
    }());
    _emit();
    _advanced.add(null);
  }

  void _cancelCrossfade() {
    _fadeToken++;
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final fade = _fadeSlot;
    _fadeSlot = null;
    if (fade != null) {
      unawaited(() async {
        try {
          await fade.player.stop();
          await fade.player.dispose();
        } catch (_) {}
      }());
      unawaited(_slot.player.setVolume(_volume));
    }
  }

  // --------------------------------------------------------------- efeitos

  @override
  Future<void> applyEffects(AudioFx fx) async {
    _fx = fx;
    await _applyEffectsTo(_slot);
    final fade = _fadeSlot;
    if (fade != null) await _applyEffectsTo(fade);
  }

  Future<void> _applyEffectsTo(_Slot slot) async {
    final eq = slot.eq;
    final loud = slot.loudness;
    if (eq == null || loud == null) return;
    try {
      await eq.setEnabled(_fx.eqEnabled);
      if (_fx.eqEnabled) {
        final params = await eq.parameters.timeout(const Duration(seconds: 3));
        for (var i = 0; i < params.bands.length; i++) {
          final g = i < _fx.gains.length ? _fx.gains[i] : 0.0;
          await params.bands[i].setGain(
            g.clamp(params.minDecibels, params.maxDecibels),
          );
        }
      }
      await loud.setEnabled(_fx.loudnessDb > 0);
      await loud.setTargetGain(_fx.loudnessDb);
    } catch (_) {
      // Efeitos indisponíveis neste aparelho/estado: a reprodução segue normal.
    }
  }

  @override
  Future<EqualizerInfo?> equalizerInfo() async {
    final eq = _slot.eq;
    if (eq == null) return null;
    try {
      final p = await eq.parameters.timeout(const Duration(seconds: 2));
      return EqualizerInfo(
        minDb: p.minDecibels,
        maxDb: p.maxDecibels,
        frequencies: [for (final b in p.bands) b.centerFrequency],
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    _cancelCrossfade();
    for (final s in _subs) {
      await s.cancel();
    }
    await _slot.player.dispose();
    await _controller.close();
    await _positions.close();
    await _advanced.close();
    await _advanceFailed.close();
  }
}

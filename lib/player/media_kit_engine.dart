import 'dart:async';
import 'dart:math' as math;

import 'package:media_kit/media_kit.dart' hide Playlist, Track;
import 'package:media_kit/media_kit.dart' as mk show Playlist;

import '../data/models.dart';
import 'player_engine.dart';

/// Converte a URI da faixa no que o mpv entende: arquivos locais viram caminho puro
/// (o mpv não desfaz o `%20` de todas as URIs `file:`).
String mediaKitSource(String uri) {
  if (uri.startsWith('file:')) {
    try {
      return Uri.parse(uri).toFilePath();
    } catch (_) {}
  }
  return uri;
}

/// Um player (instância do mpv) e o que o motor precisa saber dele. O crossfade
/// abre um segundo player e troca de player ao terminar a rampa.
class _Slot {
  _Slot()
    : player = Player(
        configuration: const PlayerConfiguration(title: 'RESONANCE'),
      );

  final Player player;

  /// A playlist do mpv tem [próxima] no índice 1 (gapless).
  bool hasQueuedNext = false;

  /// Há uma faixa carregada neste player (false depois de `stop`).
  bool opened = false;

  /// Entre `open` e a duração ficar conhecida.
  bool loading = false;

  /// Fator da rampa do crossfade (0 a 1); o volume final multiplica pelo volume geral.
  double fade = 1;

  Future<void> setProperty(String name, String value) async {
    final native = player.platform;
    if (native is NativePlayer) await native.setProperty(name, value);
  }
}

/// Motor de áudio do desktop (Windows, Linux e macOS) sobre o mpv, via media_kit.
/// Mesmo contrato do motor do Android: gapless, crossfade, velocidade, volume,
/// equalizador de 5 bandas e reforço de volume.
class MediaKitEngine implements PlayerEngine {
  MediaKitEngine() {
    _slot = _Slot();
    _bind(_slot);
  }

  /// Bandas do equalizador (Hz): as mesmas cinco do Android, para os presets valerem igual.
  static const eqFrequencies = <double>[60, 230, 910, 3600, 14000];
  static const eqRangeDb = 12.0;
  static const _crossfadeLead = Duration(milliseconds: 500);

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
  double _volume = 1.0;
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
      p.stream.playing.listen((_) => _emit()),
      p.stream.completed.listen((_) => _emit()),
      p.stream.buffering.listen((_) => _emit()),
      p.stream.duration.listen((d) {
        if (d > Duration.zero && slot.loading) slot.loading = false;
        _emit();
      }),
      p.stream.position.listen((pos) => _onPosition(slot, pos)),
      p.stream.playlist.listen((pl) => _onIndex(slot, pl.index)),
      p.stream.error.listen(_onPlayerError),
    ]);
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(state);
  }

  void _onPlayerError(String error) {
    final at = _advancedAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 3)) {
      _advancedAt = null;
      _advanceFailed.add(null);
    }
  }

  void _onIndex(_Slot slot, int index) {
    if (slot != _slot || index != 1 || !slot.hasQueuedNext) return;
    slot.hasQueuedNext = false;
    _advancedAt = DateTime.now();
    _nextUri = null;
    _chain = _chain.then((_) async {
      try {
        await slot.player.remove(0);
      } catch (_) {}
    });
    _advanced.add(null);
  }

  void _onPosition(_Slot slot, Duration p) {
    if (slot != _slot) return;
    if (!_positions.isClosed) _positions.add(p);
    if (_crossfade == Duration.zero ||
        _nextUri == null ||
        _fadeSlot != null ||
        _starting) {
      return;
    }
    final player = slot.player;
    final d = player.state.duration;
    // Começa um pouco antes: abrir o segundo player leva algumas centenas de ms.
    if (d > _crossfade * 3 &&
        player.state.playing &&
        d - p <= _crossfade + _crossfadeLead) {
      unawaited(_startCrossfade());
    }
  }

  // ------------------------------------------------------------ estado

  @override
  Stream<EngineState> get states => _controller.stream;

  @override
  Stream<Duration> get positionStream async* {
    yield _slot.player.state.position;
    yield* _positions.stream;
  }

  @override
  Stream<void> get advanced => _advanced.stream;

  @override
  Stream<void> get advanceFailed => _advanceFailed.stream;

  @override
  EngineState get state {
    final slot = _slot;
    final s = slot.player.state;
    final EngineProcessing processing;
    if (!slot.opened) {
      processing = EngineProcessing.idle;
    } else if (s.completed && !slot.hasQueuedNext) {
      // Com a próxima já na playlist, o fim da faixa é só a passagem gapless.
      processing = EngineProcessing.completed;
    } else if (slot.loading) {
      processing = EngineProcessing.loading;
    } else if (s.buffering) {
      processing = EngineProcessing.buffering;
    } else {
      processing = EngineProcessing.ready;
    }
    return EngineState(
      playing: s.playing && slot.opened,
      processing: processing,
      position: s.position,
      buffered: s.buffer,
    );
  }

  // ----------------------------------------------------------- comandos

  @override
  Future<void> load(String uri, {Duration position = Duration.zero}) async {
    _cancelCrossfade();
    _gen++;
    final gen = _gen;
    final slot = _slot;
    slot.hasQueuedNext = false;
    _nextUri = null;
    slot.opened = true;
    slot.loading = true;
    _emit();

    final errored = Completer<void>();
    final errSub = slot.player.stream.error.listen((_) {
      if (!errored.isCompleted) errored.complete();
    });
    try {
      await slot.player.open(
        mk.Playlist([Media(mediaKitSource(uri))]),
        play: false,
      );
      if (gen != _gen) {
        return; // substituída por outra carga; o handler ignora via token
      }
      await _waitLoaded(slot, errored.future);
    } on PlayerLoadException {
      if (gen == _gen) {
        slot.opened = false;
        slot.loading = false;
        _emit();
      }
      rethrow;
    } catch (e) {
      if (gen == _gen) {
        slot.opened = false;
        slot.loading = false;
        _emit();
      }
      throw PlayerLoadException('$e');
    } finally {
      await errSub.cancel();
    }
    if (gen != _gen) return;
    slot.loading = false;
    if (position > Duration.zero) await slot.player.seek(position);
    await _applyVolume(slot);
    if (_speed != 1.0) unawaited(slot.player.setRate(_speed));
    unawaited(_applyEffectsTo(slot));
    _emit();
  }

  /// Espera a duração aparecer (arquivo legível). Se o mpv relatar erro antes disso
  /// e a duração continuar sem aparecer, a faixa não decodifica.
  Future<void> _waitLoaded(_Slot slot, Future<void> errored) async {
    if (slot.player.state.duration > Duration.zero) return;
    final loaded = Completer<void>();
    final sub = slot.player.stream.duration.listen((d) {
      if (d > Duration.zero && !loaded.isCompleted) loaded.complete();
    });
    try {
      await Future.any([
        loaded.future,
        errored
            .then(
              (_) => Future<void>.delayed(const Duration(milliseconds: 600)),
            )
            .then((_) {
              if (!loaded.isCompleted) {
                throw const PlayerLoadException('Erro de reprodução');
              }
            }),
        Future<void>.delayed(const Duration(seconds: 12)).then((_) {
          if (!loaded.isCompleted) {
            throw const PlayerLoadException(
              'Tempo esgotado ao abrir o arquivo',
            );
          }
        }),
      ]);
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> play() async {
    // Não aguardar o término: o Future do player segue o ritmo do comando.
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
    final slot = _slot;
    slot.hasQueuedNext = false;
    slot.opened = false;
    slot.loading = false;
    _nextUri = null;
    await slot.player.stop();
    _emit();
  }

  // ------------------------------------------------------------ velocidade

  @override
  double get speed => _speed;

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed.clamp(0.5, 2.0);
    await _slot.player.setRate(_speed);
    await _fadeSlot?.player.setRate(_speed);
  }

  // ---------------------------------------------------------------- volume

  @override
  double get volume => _volume;

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _applyVolume(_slot);
    final fade = _fadeSlot;
    if (fade != null) await _applyVolume(fade);
  }

  Future<void> _applyVolume(_Slot slot) =>
      slot.player.setVolume(_volume * slot.fade * 100);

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
          await slot.player.remove(1);
        }
        // Com crossfade a próxima entra por um segundo player, não pela playlist.
        if (uri != null &&
            _crossfade == Duration.zero &&
            slot.opened &&
            !slot.player.state.completed) {
          await slot.player.add(Media(mediaKitSource(uri)));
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
    final next = _Slot()..fade = 0;
    try {
      await next.player.open(
        mk.Playlist([Media(mediaKitSource(uri))]),
        play: false,
      );
      next.opened = true;
      await _waitLoaded(next, Completer<void>().future);
      if (token != _fadeToken) {
        unawaited(next.player.dispose());
        return;
      }
      await _applyVolume(next);
      if (_speed != 1.0) await next.player.setRate(_speed);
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
      // Em pausa a rampa espera; uma faixa que já acabou não tem mais o que esperar.
      if (!old.player.state.playing && !old.player.state.completed) return;
      elapsed += 100;
      final f = (elapsed / total).clamp(0.0, 1.0);
      old.fade = 1 - f;
      next.fade = f;
      unawaited(_applyVolume(old));
      unawaited(_applyVolume(next));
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
    unawaited(() async {
      try {
        await old.player.stop();
        await old.player.dispose();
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
      _slot.fade = 1;
      unawaited(_applyVolume(_slot));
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

  /// Cadeia de filtros do mpv (`af`) para o equalizador e o reforço de volume.
  /// Vazia = sem filtros.
  static String filterChain(AudioFx fx) {
    final parts = <String>[];
    if (fx.eqEnabled) {
      for (var i = 0; i < eqFrequencies.length; i++) {
        final g = (i < fx.gains.length ? fx.gains[i] : 0.0).clamp(
          -eqRangeDb,
          eqRangeDb,
        );
        if (g.abs() < 0.05) continue;
        parts.add(
          'equalizer=f=${eqFrequencies[i].round()}:t=o:w=2:g=${g.toStringAsFixed(2)}',
        );
      }
    }
    if (fx.loudnessDb > 0) {
      parts.add('volume=${math.min(fx.loudnessDb, 15).toStringAsFixed(2)}dB');
    }
    return parts.isEmpty ? '' : 'lavfi=[${parts.join(',')}]';
  }

  Future<void> _applyEffectsTo(_Slot slot) async {
    try {
      await slot.setProperty('af', filterChain(_fx));
    } catch (_) {
      // Efeitos indisponíveis: a reprodução segue normal.
    }
  }

  @override
  Future<EqualizerInfo?> equalizerInfo() async => const EqualizerInfo(
    minDb: -eqRangeDb,
    maxDb: eqRangeDb,
    frequencies: eqFrequencies,
  );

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

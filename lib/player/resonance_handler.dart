import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../data/artwork_cache.dart';
import '../data/models.dart';
import '../data/preferences_store.dart';
import '../data/track.dart';
import 'loop_bubble.dart';
import 'player_engine.dart';
import 'queue_model.dart';

/// Estado do timer de sono: parar em X minutos ou ao fim da faixa atual.
class SleepState {
  const SleepState({this.endsAt, this.atTrackEnd = false});
  final DateTime? endsAt;
  final bool atTrackEnd;
  bool get active => endsAt != null || atTrackEnd;

  static const off = SleepState();
}

/// Único serviço de reprodução do app. Roda no serviço de mídia em primeiro plano
/// (audio_service), então continua tocando com a tela apagada/app em segundo plano.
class ResonanceHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  ResonanceHandler({
    required this._engine,
    required this._artwork,
    this._persistence,
    QueueModel? queueModel,
  }) : _q = queueModel ?? QueueModel() {
    _engine.states.listen(_onEngineState);
    _engine.advanced.listen((_) => _onAdvanced());
    _engine.advanceFailed.listen(
      (_) => unawaited(_loadCurrent(autoplay: true)),
    );
    _engine.positionStream.listen((p) {
      _onPosition(p);
      if (_engine.state.playing) _tickLoop(p);
    });
    _publish(_engine.state);
    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_engine.state.playing) {
        _persistence?.savePosition(_engine.state.position);
      }
    });
  }

  final PlayerEngine _engine;
  final ArtworkProvider _artwork;
  final PlaybackPersistence? _persistence;
  final QueueModel _q;
  final _errors = StreamController<String>.broadcast();
  Timer? _saveTimer;
  Timer? _sleepTimer;
  Timer? _clickTimer;
  int _clicks = 0;

  int _loadToken = 0;
  int _failures = 0;
  EngineProcessing _lastProcessing = EngineProcessing.idle;
  bool _armed = false;
  bool _counted = false;

  QueueModel get model => _q;
  Track? get currentTrack => _q.current;

  /// A música que toca depois desta (null se a fila acaba ou repete a mesma).
  Track? get nextTrack {
    if (_q.isEmpty) return null;
    final n = _q.nextIndex(auto: true);
    return n == null || n == _q.index ? null : _q.items[n];
  }

  Stream<String> get errors => _errors.stream;
  Stream<Duration> get positionStream => _engine.positionStream;

  /// Posição de agora, direto do motor.
  Duration get position => _engine.state.position;

  /// Chamado uma vez por reprodução "válida" (30 s ouvidos ou metade da faixa).
  void Function(Track track)? onTrackPlayed;

  /// Árvore de navegação para Android Auto/Bluetooth (preenchida pelo controlador).
  List<MediaItem> Function(String parentId)? browseChildren;
  Future<void> Function(String mediaId)? browsePlay;

  // ---------------------------------------------------------------- comandos

  /// Define a fila e começa a tocar [start].
  Future<void> playQueue(List<Track> tracks, int start) async {
    if (tracks.isEmpty) return;
    _q.setQueue(tracks, start);
    _publishQueue();
    await _loadCurrent(autoplay: true);
  }

  /// Restaura a última sessão sem iniciar a reprodução.
  Future<void> restore({
    required List<Track> tracks,
    required int index,
    required Duration position,
    required bool shuffle,
    required RepeatMode repeat,
  }) async {
    if (!_q.isEmpty || tracks.isEmpty) return;
    _q.shuffle = shuffle;
    _q.repeat = repeat;
    _q.restoreOrder(tracks, index);
    _publishQueue();
    await _loadCurrent(autoplay: false, position: position);
  }

  void applyModes({required bool shuffle, required RepeatMode repeat}) {
    _q.shuffle = shuffle;
    _q.repeat = repeat;
    _publish(_engine.state);
  }

  @override
  Future<void> play() async {
    if (_q.current == null) return;
    if (_cancelRest()) {
      // Play no meio do respiro do loop: recomeça o trecho já.
      await _engine.seek(_loop.value!.region.start);
    }
    if (_engine.state.processing == EngineProcessing.idle) {
      await _loadCurrent(autoplay: true, position: _resumeFrom);
      return;
    }
    await _engine.play();
  }

  Duration _resumeFrom = Duration.zero;

  @override
  Future<void> pause() async {
    if (_cancelRest()) {
      await _engine.seek(_loop.value!.region.start);
      _publish(_engine.state);
    }
    await _engine.pause();
    _persistence?.savePosition(_engine.state.position);
  }

  @override
  Future<void> stop() async {
    clearLoop(resume: false);
    _loadToken++;
    _resumeFrom = _engine.state.position;
    await _persistence?.savePosition(_resumeFrom);
    await _engine.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    final resting = _cancelRest();
    final active = _loop.value;
    if (active != null) {
      // Pular para depois do trecho "estoura" a bolha; antes dele, ela espera.
      if (position >= active.region.end) {
        clearLoop(resume: false);
      } else {
        _jumping = false;
        _setGain(1);
      }
    }
    await _engine.seek(position);
    if (resting) await _engine.play();
  }

  @override
  Future<void> skipToNext() async {
    final next = _q.nextIndex();
    if (next == null) return;
    _q.index = next;
    _publish(_engine.state);
    await _loadCurrent(autoplay: true);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_engine.state.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final prev = _q.previousIndex();
    if (prev == null) {
      await seek(Duration.zero);
      return;
    }
    _q.index = prev;
    _publish(_engine.state);
    await _loadCurrent(autoplay: true);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _q.length) return;
    _q.index = index;
    _publish(_engine.state);
    await _loadCurrent(autoplay: true);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    _q.setShuffle(shuffleMode != AudioServiceShuffleMode.none);
    _publishQueue();
    _publish(_engine.state);
    _scheduleNext();
    unawaited(_persistModes());
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _q.repeat = switch (repeatMode) {
      AudioServiceRepeatMode.one => RepeatMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => RepeatMode.all,
      AudioServiceRepeatMode.none => RepeatMode.off,
    };
    _publish(_engine.state);
    _scheduleNext();
    unawaited(_persistModes());
  }

  @override
  Future<void> removeQueueItemAt(int index) async {
    if (index < 0 || index >= _q.length) return;
    final wasCurrent = index == _q.index;
    final wasPlaying = _engine.state.playing;
    _q.removeAt(index);
    _publishQueue();
    if (!wasCurrent) {
      _publish(_engine.state);
      _scheduleNext();
      return;
    }
    if (_q.isEmpty) {
      clearLoop(resume: false);
      _loadToken++;
      await _engine.stop();
      mediaItem.add(null);
      _publish(_engine.state);
      return;
    }
    await _loadCurrent(autoplay: wasPlaying);
  }

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    _q.move(oldIndex, newIndex);
    _publishQueue();
    _publish(_engine.state);
    _scheduleNext();
  }

  /// Aplica edições de metadados/capa às faixas já na fila e à faixa atual.
  void updateTracks(Map<String, Track> updated) {
    if (_q.isEmpty) return;
    final before = _q.current;
    _q.replaceByKey(updated);
    _publishQueue();
    final now = _q.current;
    if (now != null && now != before) {
      mediaItem.add(_toItem(now));
      unawaited(_attachArtwork(now, _loadToken));
    }
  }

  void playNext(Track track) {
    final wasEmpty = _q.isEmpty;
    _q.insertNext(track);
    _publishQueue();
    if (wasEmpty) {
      unawaited(_loadCurrent(autoplay: false));
    } else {
      _scheduleNext();
    }
  }

  void enqueueTrack(Track track) {
    final wasEmpty = _q.isEmpty;
    _q.enqueue(track);
    _publishQueue();
    if (wasEmpty) {
      unawaited(_loadCurrent(autoplay: false));
    } else {
      _scheduleNext();
    }
  }

  /// Vários de uma vez (seleção em lote). Mantém a ordem recebida.
  void playNextAll(List<Track> tracks) {
    for (final t in tracks.reversed) {
      playNext(t);
    }
  }

  void enqueueAll(List<Track> tracks) {
    for (final t in tracks) {
      enqueueTrack(t);
    }
  }

  // ------------------------------------------------------------ velocidade

  double get speed => _engine.speed;

  @override
  Future<void> setSpeed(double speed) async {
    await _engine.setSpeed(speed.clamp(0.5, 2.0));
    unawaited(Future.sync(() => _persistence?.saveSpeed(_engine.speed)));
    _publish(_engine.state);
  }

  // --------------------------------------------------- transições e efeitos

  bool _gapless = true;
  bool get gapless => _gapless;
  set gapless(bool v) {
    _gapless = v;
    _scheduleNext();
  }

  Duration get crossfade => _engine.crossfade;
  set crossfade(Duration d) {
    _engine.crossfade = d;
    _scheduleNext();
  }

  /// Volume geral (0 a 1). Só o desktop usa; no Android vale o volume do aparelho.
  double get volume => _volume;
  Future<void> setVolume(double v) {
    _volume = v.clamp(0.0, 1.0);
    return _engine.setVolume(_volume * _gain);
  }

  Future<void> applyEffects(AudioFx fx) => _engine.applyEffects(fx);
  Future<EqualizerInfo?> equalizerInfo() => _engine.equalizerInfo();

  /// Diz ao motor qual é a próxima faixa, para a troca sem pausa. Sem próxima
  /// (ou com repetir-uma/timer de fim de faixa) a transição segue o fluxo normal.
  void _scheduleNext() {
    String? uri;
    final wantsPrepared = _gapless || _engine.crossfade > Duration.zero;
    if (wantsPrepared &&
        !_sleep.value.atTrackEnd &&
        _loop.value == null &&
        _q.repeat != RepeatMode.one &&
        !_q.isEmpty) {
      final n = _q.nextIndex(auto: true);
      if (n != null && n != _q.index) uri = _q.items[n].uri;
    }
    unawaited(_engine.prepareNext(uri));
    // A capa da próxima já fica pronta para quando a troca acontecer.
    final next = nextTrack;
    if (next != null) _artwork.prefetch(next);
  }

  void _onAdvanced() {
    final next = _q.nextIndex(auto: true);
    if (next == null || next == _q.index || _q.isEmpty) return;
    _q.index = next;
    final track = _q.current!;
    _dropStaleLoop(track);
    final token = ++_loadToken;
    _failures = 0;
    _armed = false;
    _counted = false;
    _resumeFrom = Duration.zero;
    mediaItem.add(_toItem(track));
    _persistence?.saveQueue(_q.items.map((t) => t.key).toList(), _q.index);
    _persistence?.savePosition(Duration.zero);
    unawaited(_attachArtwork(track, token));
    _publish(_engine.state);
    _scheduleNext();
  }

  // ------------------------------------------------------------ timer de sono

  final ValueNotifier<SleepState> _sleep = ValueNotifier(SleepState.off);
  ValueListenable<SleepState> get sleep => _sleep;

  void startSleepTimer(Duration d) {
    _sleepTimer?.cancel();
    _sleepTimer = Timer(d, _sleepFired);
    _sleep.value = SleepState(endsAt: DateTime.now().add(d));
    _scheduleNext();
  }

  void sleepAtTrackEnd() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleep.value = const SleepState(atTrackEnd: true);
    _scheduleNext();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleep.value = SleepState.off;
    _scheduleNext();
  }

  Future<void> _sleepFired() async {
    _sleepTimer = null;
    _sleep.value = SleepState.off;
    await pause();
    _scheduleNext();
  }

  // ------------------------------------------------------------ Loop Bubble

  final ValueNotifier<ActiveLoop?> _loop = ValueNotifier(null);

  /// O trecho que está em repetição agora, ou null.
  ValueListenable<ActiveLoop?> get loop => _loop;

  double _volume = 1;

  /// Fator das transições do loop (0 a 1), multiplicado pelo volume geral.
  double _gain = 1;
  Timer? _loopTicker;
  Timer? _loopRest;

  /// Entre pedir a volta e a posição realmente voltar.
  bool _jumping = false;

  /// Liga a bolha na faixa atual, ou ajusta a que já está ligada.
  Future<void> setLoop(LoopRegion region) async {
    final track = _q.current;
    if (track == null) return;
    final fitted = region.fit(track.duration);
    final before = _loop.value;
    final resting = _cancelRest();
    _jumping = false;
    _setGain(1);
    _loop.value = ActiveLoop(
      key: track.key,
      region: fitted,
      laps: before?.laps ?? 0,
    );
    // As posições do motor chegam espaçadas demais para um fade suave.
    _loopTicker ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
      if (_engine.state.playing) _tickLoop(_engine.state.position);
    });
    _scheduleNext();
    final position = _engine.state.position;
    if (position >= fitted.end || (before == null && position < fitted.start)) {
      await _engine.seek(fitted.start);
    } else if (_engine.crossfade > Duration.zero) {
      await _engine.seek(position); // desfaz um crossfade já em andamento
    }
    if (resting) await _engine.play();
  }

  /// Desliga a bolha (a música segue normalmente).
  void clearLoop({bool resume = true}) {
    if (_loop.value == null) return;
    final resting = _cancelRest();
    _loopTicker?.cancel();
    _loopTicker = null;
    _loop.value = null;
    _jumping = false;
    _setGain(1);
    _scheduleNext();
    if (resting && resume) unawaited(_engine.play());
  }

  void _dropStaleLoop(Track track) {
    if (_loop.value != null && _loop.value!.key != track.key) {
      clearLoop(resume: false);
    }
  }

  /// Cancela o respiro entre voltas; true se havia um.
  bool _cancelRest() {
    final resting = _loopRest != null;
    _loopRest?.cancel();
    _loopRest = null;
    return resting;
  }

  void _setGain(double gain) {
    if (gain == _gain) return;
    _gain = gain;
    unawaited(_engine.setVolume(_volume * gain));
  }

  void _tickLoop(Duration position) {
    final active = _loop.value;
    if (active == null || _loopRest != null) return;
    if (position < active.region.end) {
      _jumping = false;
      _setGain(loopGain(active.region, position, lapped: active.laps > 0));
    } else if (!_jumping) {
      unawaited(_wrapLoop());
    }
  }

  /// Fim do trecho: volta ao começo.
  Future<void> _wrapLoop({bool ended = false}) async {
    final active = _loop.value!;
    final region = active.region;
    _jumping = true;
    if (_sleep.value.atTrackEnd) {
      // "Parar ao fim da faixa" vale para o fim do trecho.
      _sleep.value = SleepState.off;
      await pause();
      await seek(region.start);
      return;
    }
    _loop.value = active.lap();
    if (region.transition == LoopTransition.pause) {
      _setGain(0);
      _loopRest = Timer(loopRestTime, () async {
        _loopRest = null;
        await _engine.seek(region.start);
        await _engine.play();
      });
      await _engine.pause();
      return;
    }
    _setGain(loopGain(region, region.start, lapped: true));
    await _engine.seek(region.start);
    if (ended) await _engine.play();
  }

  // --------------------------------------------------- segundo plano e mídia

  /// true (padrão): continua tocando depois de o app ser removido dos recentes.
  /// false: remover o app dos recentes para a música. Tela apagada e outros apps
  /// não são afetados: a reprodução em segundo plano continua normalmente.
  bool keepPlayingWhenClosed = true;

  /// Verdadeiro enquanto algo precisa do app vivo em segundo plano (um download).
  /// Remover o app dos recentes então só pausa: parar o serviço de mídia derrubaria
  /// o motor do Flutter e, com ele, o download.
  bool Function()? keepAlive;

  @override
  Future<void> onTaskRemoved() async {
    if (keepPlayingWhenClosed && _engine.state.playing) return;
    if (keepAlive?.call() ?? false) {
      await pause();
      return;
    }
    await stop();
  }

  /// Botão do fone/Bluetooth: 1 toque = tocar/pausar, 2 = próxima, 3 = anterior.
  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    if (button != MediaButton.media) return super.click(button);
    _clicks++;
    _clickTimer?.cancel();
    _clickTimer = Timer(const Duration(milliseconds: 380), () {
      final n = _clicks;
      _clicks = 0;
      if (n == 1) {
        final playing = _engine.state.playing || _loopRest != null;
        unawaited(playing ? pause() : play());
      } else if (n == 2) {
        unawaited(skipToNext());
      } else if (n >= 3) {
        unawaited(skipToPrevious());
      }
    });
  }

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async => browseChildren?.call(parentMediaId) ?? const [];

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async => browsePlay?.call(mediaId);

  // ------------------------------------------------------------- internos

  Future<void> _persistModes() async =>
      _persistence?.saveModes(shuffle: _q.shuffle, repeat: _q.repeat);

  MediaItem _toItem(Track t, {Uri? art}) => MediaItem(
    id: t.uri,
    title: t.title,
    artist: t.artist,
    album: t.album,
    duration: t.duration,
    artUri: art,
    extras: {'key': t.key},
  );

  void _publishQueue() {
    queue.add(_q.items.map(_toItem).toList());
    _persistence?.saveQueue(_q.items.map((t) => t.key).toList(), _q.index);
  }

  Future<void> _loadCurrent({
    required bool autoplay,
    Duration position = Duration.zero,
  }) async {
    final token = ++_loadToken;
    final track = _q.current;
    if (track == null) return;
    _resumeFrom = Duration.zero;
    _armed = false;
    _counted = false;
    _dropStaleLoop(track);
    mediaItem.add(_toItem(track));
    _persistence?.saveQueue(_q.items.map((t) => t.key).toList(), _q.index);
    try {
      await _engine.load(track.uri, position: position);
    } on PlayerLoadException {
      if (token != _loadToken) return;
      await _handleFailure(track, autoplay);
      return;
    }
    if (token != _loadToken) return;
    _failures = 0;
    if (autoplay) await _engine.play();
    unawaited(_attachArtwork(track, token));
    _scheduleNext();
  }

  Future<void> _attachArtwork(Track track, int token) async {
    final path = await _artwork.pathFor(track);
    if (path == null || token != _loadToken) return;
    mediaItem.add(_toItem(track, art: Uri.file(path)));
  }

  Future<void> _handleFailure(Track track, bool autoplay) async {
    _errors.add(
      'Não foi possível reproduzir "${track.title}". O arquivo pode ter sido '
      'removido ou o formato não é compatível com este aparelho.',
    );
    _failures++;
    if (!autoplay) return;
    final next = _q.nextIndex();
    if (next == null || next == _q.index || _failures >= _q.length) {
      _failures = 0;
      await _engine.pause();
      return;
    }
    _q.index = next;
    _publish(_engine.state);
    await _loadCurrent(autoplay: true);
  }

  void _onPosition(Duration p) {
    if (_counted || !_engine.state.playing) return;
    final t = _q.current;
    if (t == null) return;
    final half = t.duration ~/ 2;
    final threshold =
        t.duration > Duration.zero && half < const Duration(seconds: 30)
        ? half
        : const Duration(seconds: 30);
    if (p < threshold) {
      _armed = true; // só conta quem começou do início (não retomadas)
    } else if (_armed) {
      _counted = true;
      onTrackPlayed?.call(t);
    }
  }

  void _onEngineState(EngineState s) {
    if (s.processing == EngineProcessing.completed &&
        _lastProcessing != EngineProcessing.completed) {
      _lastProcessing = s.processing;
      unawaited(_onCompleted());
    } else {
      _lastProcessing = s.processing;
    }
    _publish(s);
  }

  Future<void> _onCompleted() async {
    if (_loop.value != null) {
      await _wrapLoop(ended: true); // trecho que vai até o fim da faixa
      return;
    }
    if (_sleep.value.atTrackEnd) {
      _sleep.value = SleepState.off;
      await _engine.pause();
      final next = _q.nextIndex();
      if (next == null || next == _q.index) {
        await _engine.seek(Duration.zero);
      } else {
        _q.index = next; // a próxima faixa fica pronta, em pausa
        _publish(_engine.state);
        await _loadCurrent(autoplay: false);
      }
      return;
    }
    if (_q.repeat == RepeatMode.one) {
      _armed = false;
      _counted = false;
      await _engine.seek(Duration.zero);
      await _engine.play();
      return;
    }
    final next = _q.nextIndex(auto: true);
    if (next == null) {
      await _engine.pause();
      await _engine.seek(Duration.zero);
      return;
    }
    _q.index = next;
    _publish(_engine.state);
    await _loadCurrent(autoplay: true);
  }

  void _publish(EngineState s) {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          s.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (s.processing) {
          EngineProcessing.idle => AudioProcessingState.idle,
          EngineProcessing.loading => AudioProcessingState.loading,
          EngineProcessing.buffering => AudioProcessingState.buffering,
          EngineProcessing.ready ||
          EngineProcessing.completed => AudioProcessingState.ready,
        },
        // No respiro do loop a música continua "tocando" para quem olha de fora.
        playing: s.playing || _loopRest != null,
        updatePosition: s.position,
        bufferedPosition: s.buffered,
        speed: _engine.speed,
        queueIndex: _q.index < 0 ? null : _q.index,
        repeatMode: switch (_q.repeat) {
          RepeatMode.off => AudioServiceRepeatMode.none,
          RepeatMode.all => AudioServiceRepeatMode.all,
          RepeatMode.one => AudioServiceRepeatMode.one,
        },
        shuffleMode: _q.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  Future<void> dispose() async {
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    _clickTimer?.cancel();
    _loopTicker?.cancel();
    _loopRest?.cancel();
    await _engine.dispose();
    await _errors.close();
  }
}

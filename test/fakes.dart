import 'dart:async';

import 'package:resonance/data/app_database.dart';
import 'package:resonance/data/user_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:resonance/data/artwork_cache.dart';
import 'package:resonance/data/library_source.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/player/player_engine.dart';
import 'package:resonance/player/queue_model.dart';

Map<String, Object?> rawTrack(
  int id, {
  String relativePath = 'Music/',
  String volume = 'external_primary',
  String? title,
  String? artist = 'Artista',
  String? album = 'Álbum',
  String? uri,
  String? displayName,
  int dateAdded = 0,
  int track = 1,
  int? year,
}) => {
  'id': id,
  'uri': uri ?? 'content://media/external_primary/audio/media/$id',
  'displayName': displayName ?? 'faixa$id.mp3',
  'title': title ?? 'Faixa $id',
  'artist': artist,
  'album': album,
  'albumId': 1,
  'durationMs': 180000,
  'track': track,
  'year': year ?? 2020,
  'dateAdded': dateAdded,
  'mimeType': 'audio/mpeg',
  'size': 1000,
  'relativePath': relativePath,
  'volume': volume,
};

Track makeTrack(int id) => Track.fromMap(rawTrack(id));

class FakeLibrarySource implements LibrarySource {
  FakeLibrarySource({
    this.raw = const [],
    this.granted = true,
    this.grantOnRequest = true,
  });
  List<Map<dynamic, dynamic>> raw;
  bool granted;
  bool grantOnRequest;
  Object? queryError;

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> requestPermission() async {
    if (grantOnRequest) granted = true;
    return granted;
  }

  @override
  Future<List<Map<dynamic, dynamic>>> queryMusic() async {
    if (queryError != null) throw queryError!;
    return raw;
  }

  @override
  Future<String?> artworkPath(int trackId) async => null;
  @override
  Future<String?> pickCover(String fileName) async => null;
  String? lyricsToPick;
  @override
  Future<String?> pickLyrics() async => lyricsToPick;
  @override
  Future<String> manufacturer() async => 'Xiaomi';
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openBatterySettings() async {}

  final List<String> widgetUpdates = [];
  @override
  Future<void> updateWidget({
    required String title,
    required String artist,
    required bool playing,
  }) async => widgetUpdates.add('$title|$artist|$playing');

  String? launchAction;
  @override
  Future<String?> takeLaunchAction() async {
    final a = launchAction;
    launchAction = null;
    return a;
  }

  @override
  set eventHandler(void Function(String event)? handler) =>
      this.handler = handler;
  void Function(String event)? handler;
}

class NoArtwork implements ArtworkProvider {
  @override
  Future<String?> pathFor(Track track) async => null;
  @override
  String? peek(Track track) => null;
  @override
  void prefetch(Track track) {}
}

class FakeEngine implements PlayerEngine {
  final _ctrl = StreamController<EngineState>.broadcast();
  EngineState _state = const EngineState();
  final Set<String> failingUris = {};
  final List<String> loaded = [];
  Duration position = Duration.zero;

  void _set({bool? playing, EngineProcessing? processing}) {
    _state = EngineState(
      playing: playing ?? _state.playing,
      processing: processing ?? _state.processing,
      position: position,
    );
    _ctrl.add(_state);
  }

  /// Simula o fim natural da faixa.
  void complete() => _set(processing: EngineProcessing.completed);

  @override
  Stream<EngineState> get states => _ctrl.stream;
  @override
  EngineState get state => EngineState(
    playing: _state.playing,
    processing: _state.processing,
    position: position,
  );
  final _posCtrl = StreamController<Duration>.broadcast();
  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  /// Simula o avanço da posição (e atualiza [position]).
  void emitPosition(Duration p) {
    position = p;
    _posCtrl.add(p);
  }

  @override
  double speed = 1.0;
  @override
  Future<void> setSpeed(double s) async => speed = s;

  @override
  double volume = 1.0;
  @override
  Future<void> setVolume(double v) async => volume = v;

  /// Última faixa preparada para transição sem pausa (null = nenhuma).
  String? prepared;
  final List<String?> prepareCalls = [];
  @override
  Future<void> prepareNext(String? uri) async {
    prepared = uri;
    prepareCalls.add(uri);
  }

  final _advCtrl = StreamController<void>.broadcast();
  @override
  Stream<void> get advanced => _advCtrl.stream;
  final _advFailCtrl = StreamController<void>.broadcast();
  @override
  Stream<void> get advanceFailed => _advFailCtrl.stream;

  /// Simula a passagem automática (gapless) para a faixa preparada.
  void advance() {
    if (prepared != null) loaded.add(prepared!);
    prepared = null;
    _advCtrl.add(null);
  }

  @override
  Duration crossfade = Duration.zero;

  AudioFx? lastFx;
  @override
  Future<void> applyEffects(AudioFx fx) async => lastFx = fx;
  @override
  Future<EqualizerInfo?> equalizerInfo() async => const EqualizerInfo(
    minDb: -12,
    maxDb: 12,
    frequencies: [60, 230, 910, 3600, 14000],
  );

  @override
  Future<void> load(String uri, {Duration position = Duration.zero}) async {
    if (failingUris.contains(uri)) {
      throw const PlayerLoadException('formato inválido');
    }
    loaded.add(uri);
    this.position = position;
    prepared = null;
    _set(processing: EngineProcessing.ready);
  }

  @override
  Future<void> play() async => _set(playing: true);
  @override
  Future<void> pause() async => _set(playing: false);
  @override
  Future<void> seek(Duration p) async {
    position = p;
    _set(
      processing: _state.processing == EngineProcessing.completed
          ? EngineProcessing.ready
          : null,
    );
  }

  @override
  Future<void> stop() async =>
      _set(playing: false, processing: EngineProcessing.idle);
  @override
  Future<void> dispose() async {}
}

class MemoryPersistence implements PlaybackPersistence {
  List<String> keys = [];
  int index = -1;
  Duration position = Duration.zero;
  bool shuffle = false;
  RepeatMode repeat = RepeatMode.off;

  @override
  Future<void> saveQueue(List<String> keys, int index) async {
    this.keys = keys;
    this.index = index;
  }

  @override
  Future<void> savePosition(Duration position) async =>
      this.position = position;

  @override
  Future<void> saveModes({
    required bool shuffle,
    required RepeatMode repeat,
  }) async {
    this.shuffle = shuffle;
    this.repeat = repeat;
  }

  double speed = 1.0;
  @override
  Future<void> saveSpeed(double speed) async => this.speed = speed;
}

/// Banco SQLite em memória (um novo, vazio, a cada chamada).
Future<AppDatabase> openTestDb() {
  sqfliteFfiInit();
  return AppDatabase.open(databaseFactoryFfi, inMemoryDatabasePath);
}

/// Dados do usuário só em memória: os testes de interface não podem esperar
/// o SQLite (que trabalha em outro isolate, fora do relógio falso).
class MemoryUserStore implements UserStore {
  List<Playlist> _playlists = [];
  final Set<String> _favorites = {};
  final Map<String, PlayStat> _stats = {};
  final Map<String, TrackEdit> _edits = {};
  final Map<String, String> _lyrics = {};
  final Map<String, List<SavedBubble>> _bubbles = {};

  @override
  Future<UserData> loadAll() async => UserData(
    playlists: List.of(_playlists),
    favorites: Set.of(_favorites),
    stats: Map.of(_stats),
    edits: Map.of(_edits),
    lyrics: Map.of(_lyrics),
    bubbles: Map.of(_bubbles),
  );

  @override
  Future<void> savePlaylists(List<Playlist> list) async =>
      _playlists = List.of(list);

  @override
  Future<void> setFavorite(String key, bool on) async =>
      on ? _favorites.add(key) : _favorites.remove(key);

  @override
  Future<void> addFavorites(Iterable<String> keys) async =>
      _favorites.addAll(keys);

  @override
  Future<void> saveStat(String key, PlayStat stat) async => _stats[key] = stat;

  @override
  Future<void> saveEdit(String key, TrackEdit? edit) async =>
      edit == null || edit.isEmpty ? _edits.remove(key) : _edits[key] = edit;

  @override
  Future<void> saveLyrics(String key, String? text) async =>
      text == null || text.trim().isEmpty
      ? _lyrics.remove(key)
      : _lyrics[key] = text;

  @override
  Future<void> saveBubbles(String key, List<SavedBubble> list) async =>
      list.isEmpty ? _bubbles.remove(key) : _bubbles[key] = List.of(list);

  @override
  Future<void> replaceAll(UserData data) async {
    _playlists = List.of(data.playlists);
    _favorites
      ..clear()
      ..addAll(data.favorites);
    _stats
      ..clear()
      ..addAll(data.stats);
    _edits
      ..clear()
      ..addAll(data.edits);
    _lyrics
      ..clear()
      ..addAll(data.lyrics);
    _bubbles
      ..clear()
      ..addAll(data.bubbles);
  }

  @override
  Future<void> merge(UserData data) async {
    for (final p in data.playlists) {
      final i = _playlists.indexWhere((e) => e.id == p.id);
      i < 0 ? _playlists.add(p) : _playlists[i] = p;
    }
    _favorites.addAll(data.favorites);
    _stats.addAll(data.stats);
    _edits.addAll(data.edits);
    _lyrics.addAll(data.lyrics);
    _bubbles.addAll(data.bubbles);
  }

  @override
  Future<void> close() async {}
}

import 'dart:convert';
import 'dart:ui' show Size;

import 'package:shared_preferences/shared_preferences.dart';

import '../player/queue_model.dart';
import 'models.dart';

/// Persistência local (armazenamento privado do app): favoritos, configurações
/// e estado de reprodução. Nunca guarda nem copia arquivos de áudio.
class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.keys,
    required this.index,
    required this.position,
    required this.shuffle,
    required this.repeat,
  });
  final List<String> keys;
  final int index;
  final Duration position;
  final bool shuffle;
  final RepeatMode repeat;
}

abstract class PlaybackPersistence {
  Future<void> saveQueue(List<String> keys, int index);
  Future<void> savePosition(Duration position);
  Future<void> saveModes({required bool shuffle, required RepeatMode repeat});
  Future<void> saveSpeed(double speed);
}

class PreferencesStore implements PlaybackPersistence {
  PreferencesStore(this._prefs);
  final SharedPreferences _prefs;

  static Future<PreferencesStore> open() async =>
      PreferencesStore(await SharedPreferences.getInstance());

  static const _kFavorites = 'favorites';
  static const _kTheme = 'theme';
  static const _kShuffle = 'shuffle';
  static const _kRepeat = 'repeat';
  static const _kQueue = 'queue';
  static const _kIndex = 'queueIndex';
  static const _kPosition = 'positionMs';
  static const _kLastScan = 'lastScanMs';

  static const _kKeepPlaying = 'keepPlayingWhenClosed';

  bool readKeepPlaying() => _prefs.getBool(_kKeepPlaying) ?? true;
  Future<void> saveKeepPlaying(bool v) => _prefs.setBool(_kKeepPlaying, v);

  static const _kPlaylists = 'playlists';
  static const _kEdits = 'trackEdits';
  static const _kStats = 'playStats';
  static const _kLyrics = 'lyrics';
  static const _kFx = 'audioFx';
  static const _kSpeed = 'speed';
  static const _kCrossfade = 'crossfadeSec';
  static const _kGapless = 'gapless';
  static const _kCoverColors = 'coverColors';
  static const _kVisualizer = 'visualizer';

  static const _kVolume = 'volume';
  static const _kSidebar = 'desktopPanel';

  static const _kSyncRevision = 'syncRevision';

  /// Revisão das playlists publicada para a sincronização com o computador (0 = nunca).
  int readSyncRevision() => _prefs.getInt(_kSyncRevision) ?? 0;
  Future<void> saveSyncRevision(int v) => _prefs.setInt(_kSyncRevision, v);

  static const _kSyncLastId = 'syncLastId';

  /// Último pedido de sincronização aplicado (para nunca aplicar o mesmo duas vezes).
  String readSyncLastId() => _prefs.getString(_kSyncLastId) ?? '';
  Future<void> saveSyncLastId(String v) => _prefs.setString(_kSyncLastId, v);

  double readVolume() => (_prefs.getDouble(_kVolume) ?? 1.0).clamp(0.0, 1.0);
  Future<void> saveVolume(double v) => _prefs.setDouble(_kVolume, v);

  /// Painel lateral do desktop: 'queue', 'lyrics', 'playing' ou vazio (fechado).
  String readPanel() => _prefs.getString(_kSidebar) ?? '';
  Future<void> savePanel(String v) => _prefs.setString(_kSidebar, v);

  /// Tamanho da janela do desktop da última vez (largura, altura).
  Size? readWindowSize() {
    final w = _prefs.getDouble('winW');
    final h = _prefs.getDouble('winH');
    if (w == null || h == null || w < 900 || h < 560) return null;
    return Size(w, h);
  }

  Future<void> saveWindowSize(Size size) async {
    await _prefs.setDouble('winW', size.width);
    await _prefs.setDouble('winH', size.height);
  }

  double readSpeed() => (_prefs.getDouble(_kSpeed) ?? 1.0).clamp(0.5, 2.0);

  @override
  Future<void> saveSpeed(double v) => _prefs.setDouble(_kSpeed, v);

  /// Duração do crossfade em segundos (0 = desligado).
  int readCrossfade() => (_prefs.getInt(_kCrossfade) ?? 0).clamp(0, 12);
  Future<void> saveCrossfade(int sec) => _prefs.setInt(_kCrossfade, sec);

  bool readGapless() => _prefs.getBool(_kGapless) ?? true;
  Future<void> saveGapless(bool v) => _prefs.setBool(_kGapless, v);

  bool readCoverColors() => _prefs.getBool(_kCoverColors) ?? false;
  Future<void> saveCoverColors(bool v) => _prefs.setBool(_kCoverColors, v);

  bool readVisualizer() => _prefs.getBool(_kVisualizer) ?? true;
  Future<void> saveVisualizer(bool v) => _prefs.setBool(_kVisualizer, v);

  AudioFx readAudioFx() {
    final raw = _prefs.getString(_kFx);
    if (raw == null) return const AudioFx();
    try {
      return AudioFx.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return const AudioFx();
    }
  }

  Future<void> saveAudioFx(AudioFx fx) =>
      _prefs.setString(_kFx, jsonEncode(fx.toJson()));

  Map<String, PlayStat> readStats() {
    final raw = _prefs.getString(_kStats);
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: PlayStat.fromJson(
            (e.value as Map).cast<String, dynamic>(),
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveStats(Map<String, PlayStat> stats) => _prefs.setString(
    _kStats,
    jsonEncode({for (final e in stats.entries) e.key: e.value.toJson()}),
  );

  /// Letras (texto puro ou LRC) por chave de faixa. Ficam só no armazenamento do app.
  Map<String, String> readLyrics() {
    final raw = _prefs.getString(_kLyrics);
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: e.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveLyrics(Map<String, String> lyrics) =>
      _prefs.setString(_kLyrics, jsonEncode(lyrics));

  /// Playlists ficam em um único JSON (lista de nomes + chaves de faixas).
  List<Playlist> readPlaylists() {
    final raw = _prefs.getString(_kPlaylists);
    if (raw == null) return [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          Playlist.fromJson((j as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlaylists(List<Playlist> list) => _prefs.setString(
    _kPlaylists,
    jsonEncode([for (final p in list) p.toJson()]),
  );

  Map<String, TrackEdit> readEdits() {
    final raw = _prefs.getString(_kEdits);
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: TrackEdit.fromJson(
            (e.value as Map).cast<String, dynamic>(),
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveEdits(Map<String, TrackEdit> edits) => _prefs.setString(
    _kEdits,
    jsonEncode({for (final e in edits.entries) e.key: e.value.toJson()}),
  );

  Set<String> readFavorites() =>
      (_prefs.getStringList(_kFavorites) ?? const []).toSet();
  Future<void> saveFavorites(Set<String> keys) =>
      _prefs.setStringList(_kFavorites, keys.toList());

  /// 'system' | 'dark' | 'light'
  String readTheme() => _prefs.getString(_kTheme) ?? 'system';
  Future<void> saveTheme(String value) => _prefs.setString(_kTheme, value);

  DateTime? readLastScan() {
    final ms = _prefs.getInt(_kLastScan);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastScan(DateTime t) =>
      _prefs.setInt(_kLastScan, t.millisecondsSinceEpoch);

  PlaybackSnapshot? readPlayback() {
    final keys = _prefs.getStringList(_kQueue);
    final shuffle = _prefs.getBool(_kShuffle) ?? false;
    final repeatIdx = _prefs.getInt(_kRepeat) ?? 0;
    final repeat =
        RepeatMode.values[repeatIdx.clamp(0, RepeatMode.values.length - 1)];
    if (keys == null || keys.isEmpty) return null;
    return PlaybackSnapshot(
      keys: keys,
      index: _prefs.getInt(_kIndex) ?? 0,
      position: Duration(milliseconds: _prefs.getInt(_kPosition) ?? 0),
      shuffle: shuffle,
      repeat: repeat,
    );
  }

  /// Preferências de shuffle/repeat valem mesmo sem fila salva.
  ({bool shuffle, RepeatMode repeat}) readModes() {
    final repeatIdx = _prefs.getInt(_kRepeat) ?? 0;
    return (
      shuffle: _prefs.getBool(_kShuffle) ?? false,
      repeat:
          RepeatMode.values[repeatIdx.clamp(0, RepeatMode.values.length - 1)],
    );
  }

  @override
  Future<void> saveQueue(List<String> keys, int index) async {
    await _prefs.setStringList(_kQueue, keys);
    await _prefs.setInt(_kIndex, index);
  }

  @override
  Future<void> savePosition(Duration position) =>
      _prefs.setInt(_kPosition, position.inMilliseconds);

  @override
  Future<void> saveModes({
    required bool shuffle,
    required RepeatMode repeat,
  }) async {
    await _prefs.setBool(_kShuffle, shuffle);
    await _prefs.setInt(_kRepeat, repeat.index);
  }
}

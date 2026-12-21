import 'dart:convert';
import 'dart:ui' show Size;

import 'package:shared_preferences/shared_preferences.dart';

import '../player/queue_model.dart';
import 'models.dart';
import 'user_data.dart';

/// Persistência local (armazenamento privado do app): configurações e estado de
/// reprodução. Playlists, favoritas, contadores, edições e letras ficam no SQLite
/// (`AppDatabase`). Nunca guarda nem copia arquivos de áudio.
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

  static const _kShuffle = 'shuffle';
  static const _kRepeat = 'repeat';
  static const _kQueue = 'queue';
  static const _kIndex = 'queueIndex';
  static const _kPosition = 'positionMs';
  static const _kLastScan = 'lastScanMs';

  static const _kKeepPlaying = 'keepPlayingWhenClosed';

  bool readKeepPlaying() => _prefs.getBool(_kKeepPlaying) ?? true;
  Future<void> saveKeepPlaying(bool v) => _prefs.setBool(_kKeepPlaying, v);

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

  // ------------------------------------------------- formato antigo (migração)

  // Até a versão 2.2 estes dados ficavam aqui, em JSON. Hoje vivem no SQLite;
  // estas leituras existem só para migrá-los na primeira abertura.
  static const _legacyKeys = [
    'favorites',
    'playlists',
    'trackEdits',
    'playStats',
    'lyrics',
  ];

  /// Dados no formato antigo, ou null se não sobrou nenhum.
  UserData? readLegacyData() {
    if (!_legacyKeys.any(_prefs.containsKey)) return null;
    T? json<T>(String key) {
      final raw = _prefs.getString(key);
      if (raw == null) return null;
      try {
        final v = jsonDecode(raw);
        return v is T ? v : null;
      } catch (_) {
        return null; // JSON corrompido: o app antigo também o tratava como vazio
      }
    }

    Map<String, T> map<T>(String key, T Function(Map<String, dynamic>) from) {
      final m = json<Map>(key);
      if (m == null) return {};
      final out = <String, T>{};
      for (final e in m.entries) {
        try {
          out[e.key as String] = from((e.value as Map).cast<String, dynamic>());
        } catch (_) {}
      }
      return out;
    }

    final playlists = <Playlist>[];
    for (final j in json<List>('playlists') ?? const []) {
      try {
        playlists.add(Playlist.fromJson((j as Map).cast<String, dynamic>()));
      } catch (_) {}
    }
    final lyrics = <String, String>{};
    for (final e in (json<Map>('lyrics') ?? const {}).entries) {
      if (e.key is String && e.value is String) {
        lyrics[e.key as String] = e.value as String;
      }
    }
    return UserData(
      playlists: playlists,
      favorites: (_prefs.getStringList('favorites') ?? const []).toSet(),
      stats: map('playStats', PlayStat.fromJson),
      edits: map('trackEdits', TrackEdit.fromJson),
      lyrics: lyrics,
    );
  }

  /// Apaga o formato antigo (depois de migrado para o SQLite).
  Future<void> clearLegacyData() async {
    for (final k in _legacyKeys) {
      await _prefs.remove(k);
    }
  }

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

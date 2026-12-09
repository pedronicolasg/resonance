import 'track.dart';

/// Edição feita pelo usuário dentro do RESONANCE. O arquivo de áudio original
/// nunca é modificado: só os campos não nulos sobrepõem os metadados lidos.
class TrackEdit {
  const TrackEdit({
    this.title,
    this.artist,
    this.album,
    this.year,
    this.trackNumber,
    this.coverPath,
  });

  final String? title;
  final String? artist;
  final String? album;
  final int? year;
  final int? trackNumber;
  final String? coverPath;

  bool get isEmpty =>
      title == null &&
      artist == null &&
      album == null &&
      year == null &&
      trackNumber == null &&
      coverPath == null;

  Track applyTo(Track t) => isEmpty
      ? t
      : t.copyWith(
          title: title,
          artist: artist,
          album: album,
          year: year,
          trackNumber: trackNumber,
          coverPath: coverPath,
        );

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    if (artist != null) 'artist': artist,
    if (album != null) 'album': album,
    if (year != null) 'year': year,
    if (trackNumber != null) 'trackNumber': trackNumber,
    if (coverPath != null) 'coverPath': coverPath,
  };

  factory TrackEdit.fromJson(Map<String, dynamic> j) => TrackEdit(
    title: j['title'] as String?,
    artist: j['artist'] as String?,
    album: j['album'] as String?,
    year: (j['year'] as num?)?.toInt(),
    trackNumber: (j['trackNumber'] as num?)?.toInt(),
    coverPath: j['coverPath'] as String?,
  );
}

/// Playlist: apenas um nome e uma lista ordenada de chaves de faixas (`Track.key`).
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.keys = const [],
    required this.createdMs,
  });

  final String id;
  final String name;
  final List<String> keys;
  final int createdMs;

  Playlist copyWith({String? name, List<String>? keys}) => Playlist(
    id: id,
    name: name ?? this.name,
    keys: keys ?? this.keys,
    createdMs: createdMs,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'keys': keys,
    'createdMs': createdMs,
  };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
    id: j['id'] as String,
    name: j['name'] as String,
    keys: [for (final k in (j['keys'] as List? ?? const [])) k as String],
    createdMs: (j['createdMs'] as num?)?.toInt() ?? 0,
  );
}

/// Contagem de reproduções de uma faixa (para "Mais tocadas" e "Tocadas recentemente").
class PlayStat {
  const PlayStat({this.plays = 0, this.lastMs = 0});

  final int plays;
  final int lastMs;

  PlayStat bump(int nowMs) => PlayStat(plays: plays + 1, lastMs: nowMs);

  Map<String, Object?> toJson() => {'plays': plays, 'lastMs': lastMs};

  factory PlayStat.fromJson(Map<String, dynamic> j) => PlayStat(
    plays: (j['plays'] as num?)?.toInt() ?? 0,
    lastMs: (j['lastMs'] as num?)?.toInt() ?? 0,
  );
}

/// Ajustes de áudio: equalizador e reforço de volume.
class AudioFx {
  const AudioFx({
    this.eqEnabled = false,
    this.preset = 'flat',
    this.gains = const [],
    this.loudnessDb = 0,
  });

  final bool eqEnabled;

  /// Nome do preset ('flat', 'rock'...) ou 'custom'.
  final String preset;

  /// Ganho em dB por banda (vazio = plano).
  final List<double> gains;

  /// Reforço de volume em dB (0 = desligado).
  final double loudnessDb;

  AudioFx copyWith({
    bool? eqEnabled,
    String? preset,
    List<double>? gains,
    double? loudnessDb,
  }) => AudioFx(
    eqEnabled: eqEnabled ?? this.eqEnabled,
    preset: preset ?? this.preset,
    gains: gains ?? this.gains,
    loudnessDb: loudnessDb ?? this.loudnessDb,
  );

  Map<String, Object?> toJson() => {
    'eqEnabled': eqEnabled,
    'preset': preset,
    'gains': gains,
    'loudnessDb': loudnessDb,
  };

  factory AudioFx.fromJson(Map<String, dynamic> j) => AudioFx(
    eqEnabled: j['eqEnabled'] as bool? ?? false,
    preset: j['preset'] as String? ?? 'flat',
    gains: [
      for (final g in (j['gains'] as List? ?? const [])) (g as num).toDouble(),
    ],
    loudnessDb: (j['loudnessDb'] as num?)?.toDouble() ?? 0,
  );
}

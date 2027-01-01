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

/// Como soa a emenda do Loop Bubble (a volta do fim ao começo do trecho).
enum LoopTransition {
  /// Corte direto.
  none,

  /// O som some no fim e volta no começo.
  fade,

  /// Igual ao fade, mas o som só abaixa, sem silêncio.
  dip,

  /// Um respiro de silêncio antes de recomeçar.
  pause,
}

/// Trecho de uma música que toca em repetição: a "bolha" do Loop Bubble.
class LoopRegion {
  const LoopRegion({
    required this.start,
    required this.end,
    this.transition = LoopTransition.fade,
    this.fade = const Duration(seconds: 1),
  });

  /// Menor trecho que faz sentido repetir.
  static const minLength = Duration(seconds: 2);

  final Duration start;
  final Duration end;
  final LoopTransition transition;

  /// Duração da transição ([LoopTransition.fade] e [LoopTransition.dip]).
  final Duration fade;

  Duration get length => end - start;

  /// O mesmo trecho dentro de uma faixa de duração [total] (0 = desconhecida),
  /// nunca menor que [minLength].
  LoopRegion fit(Duration total) {
    var a = start.isNegative ? Duration.zero : start;
    var b = end < a + minLength ? a + minLength : end;
    if (total > Duration.zero && b > total) {
      b = total;
      if (b - a < minLength) {
        a = b > minLength ? b - minLength : Duration.zero;
      }
    }
    return copyWith(start: a, end: b);
  }

  LoopRegion copyWith({
    Duration? start,
    Duration? end,
    LoopTransition? transition,
    Duration? fade,
  }) => LoopRegion(
    start: start ?? this.start,
    end: end ?? this.end,
    transition: transition ?? this.transition,
    fade: fade ?? this.fade,
  );

  Map<String, Object?> toJson() => {
    'startMs': start.inMilliseconds,
    'endMs': end.inMilliseconds,
    'transition': transition.name,
    'fadeMs': fade.inMilliseconds,
  };

  factory LoopRegion.fromJson(Map<String, dynamic> j) => LoopRegion(
    start: Duration(milliseconds: (j['startMs'] as num?)?.toInt() ?? 0),
    end: Duration(milliseconds: (j['endMs'] as num?)?.toInt() ?? 0),
    transition:
        LoopTransition.values.asNameMap()[j['transition']] ??
        LoopTransition.fade,
    fade: Duration(milliseconds: (j['fadeMs'] as num?)?.toInt() ?? 1000),
  );

  @override
  bool operator ==(Object other) =>
      other is LoopRegion &&
      other.start == start &&
      other.end == end &&
      other.transition == transition &&
      other.fade == fade;

  @override
  int get hashCode => Object.hash(start, end, transition, fade);
}

/// Um trecho que o usuário salvou, com nome, para repetir quando quiser.
class SavedBubble {
  const SavedBubble({required this.name, required this.region});
  final String name;
  final LoopRegion region;

  Map<String, Object?> toJson() => {'name': name, ...region.toJson()};

  factory SavedBubble.fromJson(Map<String, dynamic> j) => SavedBubble(
    name: j['name'] as String? ?? 'Bubble',
    region: LoopRegion.fromJson(j),
  );

  @override
  bool operator ==(Object other) =>
      other is SavedBubble && other.name == name && other.region == region;

  @override
  int get hashCode => Object.hash(name, region);
}

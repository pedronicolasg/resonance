const String unknownArtist = 'Artista desconhecido';
const String unknownAlbum = 'Álbum desconhecido';

class Track {
  const Track({
    required this.id,
    required this.uri,
    required this.displayName,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.relativePath,
    this.albumId = 0,
    this.trackNumber = 0,
    this.year = 0,
    this.mimeType = '',
    this.size = 0,
    this.dateAdded = 0,
    this.coverPath,
  });

  final int id;
  final String uri;
  final String displayName;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String relativePath;
  final int albumId;
  final int trackNumber;
  final int year;
  final String mimeType;
  final int size;

  /// Quando o arquivo entrou no aparelho (segundos desde 1970; 0 = desconhecido).
  final int dateAdded;

  /// Capa personalizada (arquivo no armazenamento privado do app), se houver.
  final String? coverPath;

  /// Chave estável (não depende do id do MediaStore) usada em favoritos,
  /// playlists, edições e estado salvo.
  String get key => '$relativePath$displayName';

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    int? year,
    int? trackNumber,
    String? coverPath,
  }) =>
      Track(
        id: id,
        uri: uri,
        displayName: displayName,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        duration: duration,
        relativePath: relativePath,
        albumId: albumId,
        trackNumber: trackNumber ?? this.trackNumber,
        year: year ?? this.year,
        mimeType: mimeType,
        size: size,
        dateAdded: dateAdded,
        coverPath: coverPath ?? this.coverPath,
      );

  /// Lança [FormatException] se o mapa vier incompleto.
  factory Track.fromMap(Map<dynamic, dynamic> m) {
    final id = m['id'];
    final uri = m['uri'];
    final displayName = m['displayName'];
    final relativePath = m['relativePath'];
    if (id is! num || uri is! String || displayName is! String || relativePath is! String) {
      throw const FormatException('Metadados incompletos');
    }
    final rawTitle = (m['title'] as String?)?.trim() ?? '';
    final dot = displayName.lastIndexOf('.');
    final baseName = dot > 0 ? displayName.substring(0, dot) : displayName;
    return Track(
      id: id.toInt(),
      uri: uri,
      displayName: displayName,
      title: rawTitle.isEmpty || rawTitle == '<unknown>' ? baseName : rawTitle,
      artist: _clean(m['artist'] as String?, unknownArtist),
      album: _clean(m['album'] as String?, unknownAlbum),
      duration: Duration(milliseconds: (m['durationMs'] as num?)?.toInt() ?? 0),
      relativePath: relativePath,
      albumId: (m['albumId'] as num?)?.toInt() ?? 0,
      trackNumber: ((m['track'] as num?)?.toInt() ?? 0) % 1000,
      year: (m['year'] as num?)?.toInt() ?? 0,
      mimeType: (m['mimeType'] as String?) ?? '',
      size: (m['size'] as num?)?.toInt() ?? 0,
      dateAdded: (m['dateAdded'] as num?)?.toInt() ?? 0,
    );
  }

  static String _clean(String? v, String fallback) {
    final s = v?.trim() ?? '';
    return s.isEmpty || s == '<unknown>' ? fallback : s;
  }
}

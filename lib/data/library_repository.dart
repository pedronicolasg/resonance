import 'library_source.dart';
import 'music_scope.dart';
import 'track.dart';

class LibraryRepository {
  LibraryRepository(this.source);
  final LibrarySource source;

  /// Retorna apenas faixas dentro de Music/ (volume primário). Qualquer item fora
  /// do escopo, ou com metadados inválidos, é descartado — mesmo que a fonte o envie.
  Future<List<Track>> load() async {
    final raw = await source.queryMusic();
    final seen = <String>{};
    final tracks = <Track>[];
    for (final map in raw) {
      if (!isInsideMusicFolder(
        relativePath: map['relativePath'] as String?,
        volume: map['volume'] as String?,
      )) {
        continue;
      }
      final Track track;
      try {
        track = Track.fromMap(map);
      } on FormatException {
        continue;
      }
      if (!isMediaStoreUri(track.uri) || !seen.add(track.key)) continue;
      tracks.add(track);
    }
    return tracks;
  }
}

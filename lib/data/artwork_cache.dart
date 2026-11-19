import 'library_source.dart';
import 'track.dart';

abstract class ArtworkProvider {
  Future<String?> pathFor(Track track);
}

/// Capa personalizada (se houver) ou a capa do arquivo, extraída pelo Android para o
/// cache privado do app. Nunca consulta a internet.
class ArtworkCache implements ArtworkProvider {
  ArtworkCache(this._source);
  final LibrarySource _source;
  final Map<int, Future<String?>> _futures = {};

  @override
  Future<String?> pathFor(Track track) {
    final custom = track.coverPath;
    if (custom != null) return Future.value(custom);
    return _futures.putIfAbsent(track.id, () => _source.artworkPath(track.id));
  }
}

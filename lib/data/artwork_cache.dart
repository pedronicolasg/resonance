import 'dart:async';

import 'library_source.dart';
import 'track.dart';

abstract class ArtworkProvider {
  Future<String?> pathFor(Track track);

  /// Caminho da capa se ela já foi resolvida antes (sem esperar); null se ainda não.
  /// Serve para mostrar a capa já no primeiro quadro, sem piscar a arte padrão.
  String? peek(Track track);

  /// Resolve a capa em segundo plano, para estar pronta quando for preciso
  /// (a próxima música da fila).
  void prefetch(Track track);
}

/// Capa personalizada (se houver) ou a capa do arquivo, extraída pelo sistema para o
/// cache privado do app. Nunca consulta a internet.
///
/// A capa é guardada **por álbum**: as demais músicas de um álbum reaproveitam a
/// capa que a primeira trouxe, sem extrair o mesmo arquivo de novo. Músicas sem
/// álbum conhecido (ou com capa própria, como as baixadas) continuam uma a uma.
class ArtworkCache implements ArtworkProvider {
  ArtworkCache(this._source);
  final LibrarySource _source;

  /// Uma resolução por faixa (o mesmo Future enquanto o app roda).
  final Map<int, Future<String?>> _byTrack = {};
  final Map<int, String> _trackPaths = {};

  /// Capa já conhecida de cada álbum e a extração em andamento (para quem pedir
  /// uma música do mesmo álbum nesse meio tempo esperar a mesma resposta).
  final Map<int, String> _albumPaths = {};
  final Map<int, Future<String?>> _albumPending = {};

  /// Chave do álbum, ou null quando não dá para confiar que as músicas
  /// compartilham a capa.
  int? _albumKey(Track t) =>
      t.albumId == 0 || t.album == unknownAlbum ? null : t.albumId;

  @override
  Future<String?> pathFor(Track track) {
    final custom = track.coverPath;
    if (custom != null) return Future.value(custom);
    return _byTrack.putIfAbsent(track.id, () => _resolve(track));
  }

  @override
  String? peek(Track track) {
    final custom = track.coverPath;
    if (custom != null) return custom;
    final own = _trackPaths[track.id];
    if (own != null) return own;
    final album = _albumKey(track);
    return album == null ? null : _albumPaths[album];
  }

  @override
  void prefetch(Track track) => unawaited(pathFor(track));

  Future<String?> _resolve(Track t) async {
    final album = _albumKey(t);
    String? path;
    if (album == null) {
      path = await _source.artworkPath(t.id);
    } else {
      path = _albumPaths[album];
      if (path == null) {
        final pending = _albumPending[album];
        if (pending != null) {
          path = await pending ?? await _source.artworkPath(t.id);
        } else {
          final first = _source.artworkPath(t.id);
          _albumPending[album] = first;
          try {
            path = await first;
          } finally {
            _albumPending.remove(album);
          }
          if (path != null) _albumPaths[album] = path;
        }
      }
    }
    if (path != null) _trackPaths[t.id] = path;
    return path;
  }
}

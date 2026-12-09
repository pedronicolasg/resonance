import 'package:audio_service/audio_service.dart';

import '../data/track.dart';
import 'app_controller.dart';

/// Árvore de mídia para Android Auto e outros clientes Bluetooth/carro:
/// Músicas, Álbuns, Artistas, Playlists e listas automáticas. Somente leitura.
class BrowseTree {
  BrowseTree(this.app);
  final AppController app;

  static const rootId = AudioService.browsableRootId;
  static const _maxItems = 500;

  static String _enc(String s) => Uri.encodeComponent(s);

  static String trackId(String context, String key) =>
      'trk:${_enc(context)}:${_enc(key)}';

  MediaItem _folder(String id, String title, [String? subtitle]) =>
      MediaItem(id: id, title: title, album: subtitle, playable: false);

  /// Faixas de um contexto: 'songs', 'fav', 'recent', 'most', 'played',
  /// 'album:' + nome, 'artist:' + nome ou 'pl:' + id.
  List<Track> tracksFor(String ctx) {
    if (ctx == 'songs') return app.visibleAll;
    if (ctx == 'fav') return app.autoTracks(AutoList.favorites);
    if (ctx == 'recent') return app.autoTracks(AutoList.recentlyAdded);
    if (ctx == 'most') return app.autoTracks(AutoList.mostPlayed);
    if (ctx == 'played') return app.autoTracks(AutoList.recentlyPlayed);
    if (ctx.startsWith('album:')) {
      return app.albumNamed(ctx.substring(6))?.tracks ?? const [];
    }
    if (ctx.startsWith('artist:')) {
      return app.artistNamed(ctx.substring(7))?.tracks ?? const [];
    }
    if (ctx.startsWith('pl:')) {
      final p = app.playlistById(ctx.substring(3));
      return p == null ? const [] : app.tracksOf(p);
    }
    return const [];
  }

  List<MediaItem> children(String parentId) {
    if (parentId == rootId) {
      return [
        _folder('songs', 'Músicas'),
        _folder('albums', 'Álbuns'),
        _folder('artists', 'Artistas'),
        _folder('playlists', 'Playlists'),
        _folder('fav', 'Favoritas'),
        _folder('played', 'Tocadas recentemente'),
        _folder('most', 'Mais tocadas'),
        _folder('recent', 'Adicionadas recentemente'),
      ];
    }
    switch (parentId) {
      case 'albums':
        return [
          for (final g in app.albums.take(_maxItems))
            _folder('album:${g.name}', g.name, g.subtitle),
        ];
      case 'artists':
        return [
          for (final g in app.artists.take(_maxItems))
            _folder('artist:${g.name}', g.name, g.subtitle),
        ];
      case 'playlists':
        return [for (final p in app.playlists) _folder('pl:${p.id}', p.name)];
    }
    final list = tracksFor(parentId);
    return [
      for (final t in list.take(_maxItems))
        MediaItem(
          id: trackId(parentId, t.key),
          title: t.title,
          artist: t.artist,
          album: t.album,
          duration: t.duration,
        ),
    ];
  }

  /// Toca a faixa escolhida com o contexto de onde ela veio como fila.
  Future<void> play(String mediaId) async {
    if (!mediaId.startsWith('trk:')) return;
    final parts = mediaId.substring(4).split(':');
    if (parts.length != 2) return;
    final ctx = Uri.decodeComponent(parts[0]);
    final key = Uri.decodeComponent(parts[1]);
    final list = tracksFor(ctx);
    final i = list.indexWhere((t) => t.key == key);
    if (i < 0) return;
    await app.playList(list.take(_maxItems).toList(), i);
  }
}

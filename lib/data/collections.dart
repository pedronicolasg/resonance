import '../core/formatters.dart';
import 'track.dart';

/// Álbum ou artista: um agrupamento de faixas da biblioteca.
class TrackGroup {
  TrackGroup({
    required this.name,
    required this.subtitle,
    required this.tracks,
  });

  final String name;

  /// Álbum: artista (ou "Vários artistas"). Artista: "N álbuns".
  final String subtitle;
  final List<Track> tracks;

  Duration get total => tracks.fold(Duration.zero, (a, t) => a + t.duration);
  Track get cover => tracks.first;
}

int _cmpAlbumOrder(Track a, Track b) {
  final n = a.trackNumber.compareTo(b.trackNumber);
  return n != 0 ? n : foldText(a.title).compareTo(foldText(b.title));
}

List<TrackGroup> groupAlbums(Iterable<Track> tracks) {
  final map = <String, List<Track>>{};
  for (final t in tracks) {
    map.putIfAbsent(foldText(t.album), () => []).add(t);
  }
  final groups = [
    for (final list in map.values)
      TrackGroup(
        name: list.first.album,
        subtitle: list.map((t) => foldText(t.artist)).toSet().length == 1
            ? list.first.artist
            : 'Vários artistas',
        tracks: list..sort(_cmpAlbumOrder),
      ),
  ];
  groups.sort((a, b) => foldText(a.name).compareTo(foldText(b.name)));
  return groups;
}

List<TrackGroup> groupArtists(Iterable<Track> tracks) {
  final map = <String, List<Track>>{};
  for (final t in tracks) {
    map.putIfAbsent(foldText(t.artist), () => []).add(t);
  }
  final groups = [for (final list in map.values) _artistGroup(list)];
  groups.sort((a, b) => foldText(a.name).compareTo(foldText(b.name)));
  return groups;
}

TrackGroup _artistGroup(List<Track> list) {
  final albums = list.map((t) => foldText(t.album)).toSet().length;
  list.sort((a, b) {
    final c = foldText(a.album).compareTo(foldText(b.album));
    return c != 0 ? c : _cmpAlbumOrder(a, b);
  });
  return TrackGroup(
    name: list.first.artist,
    subtitle: albums == 1 ? '1 álbum' : '$albums álbuns',
    tracks: list,
  );
}

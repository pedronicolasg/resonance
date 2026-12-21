import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/artwork_cache.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/player/resonance_handler.dart';

import 'fakes.dart';

/// Conta quantas vezes o sistema foi chamado para extrair uma capa.
class CountingSource extends FakeLibrarySource {
  final List<int> calls = [];
  final Map<int, String?> covers = {};
  Completer<void>? gate;

  @override
  Future<String?> artworkPath(int trackId) async {
    calls.add(trackId);
    await gate?.future;
    return covers[trackId];
  }
}

Track inAlbum(int id, int albumId, {String album = 'Disco', String? cover}) =>
    Track(
      id: id,
      uri: 'content://media/$id',
      displayName: 'f$id.mp3',
      title: 'F$id',
      artist: 'A',
      album: album,
      duration: Duration.zero,
      relativePath: 'Music/',
      albumId: albumId,
      coverPath: cover,
    );

class RecordingArtwork implements ArtworkProvider {
  final List<String> prefetched = [];
  @override
  Future<String?> pathFor(Track track) async => null;
  @override
  String? peek(Track track) => null;
  @override
  void prefetch(Track track) => prefetched.add(track.title);
}

void main() {
  group('Cache de capas por álbum', () {
    late CountingSource source;
    late ArtworkCache cache;
    setUp(() {
      source = CountingSource();
      cache = ArtworkCache(source);
    });

    test('as músicas do mesmo álbum reaproveitam a capa da primeira', () async {
      source.covers[1] = '/art/1.jpg';
      final a = inAlbum(1, 7);
      final b = inAlbum(2, 7);
      final c = inAlbum(3, 7);

      expect(cache.peek(b), isNull);
      expect(await cache.pathFor(a), '/art/1.jpg');
      // Depois da primeira, as outras já têm a capa sem esperar nada.
      expect(cache.peek(b), '/art/1.jpg');
      expect(await cache.pathFor(b), '/art/1.jpg');
      expect(await cache.pathFor(c), '/art/1.jpg');
      expect(source.calls, [1]);
    });

    test(
      'pedidos ao mesmo tempo para o mesmo álbum extraem uma vez só',
      () async {
        source
          ..covers[1] = '/art/1.jpg'
          ..gate = Completer<void>();
        final futures = [
          cache.pathFor(inAlbum(1, 7)),
          cache.pathFor(inAlbum(2, 7)),
          cache.pathFor(inAlbum(3, 7)),
        ];
        await Future<void>.delayed(Duration.zero);
        source.gate!.complete();
        expect(await Future.wait(futures), [
          '/art/1.jpg',
          '/art/1.jpg',
          '/art/1.jpg',
        ]);
        expect(source.calls, [1]);
      },
    );

    test('álbuns diferentes têm capas diferentes', () async {
      source
        ..covers[1] = '/art/1.jpg'
        ..covers[2] = '/art/2.jpg';
      expect(await cache.pathFor(inAlbum(1, 7)), '/art/1.jpg');
      expect(await cache.pathFor(inAlbum(2, 8)), '/art/2.jpg');
      expect(source.calls, [1, 2]);
    });

    test('sem álbum conhecido cada música traz a própria capa', () async {
      source
        ..covers[1] = '/art/1.jpg'
        ..covers[2] = '/art/2.jpg';
      final a = inAlbum(1, 0, album: unknownAlbum);
      final b = inAlbum(2, 0, album: unknownAlbum);
      expect(await cache.pathFor(a), '/art/1.jpg');
      expect(await cache.pathFor(b), '/art/2.jpg');
      expect(cache.peek(inAlbum(3, 0, album: unknownAlbum)), isNull);
    });

    test(
      'se a primeira do álbum não tem capa, a seguinte tenta a sua',
      () async {
        source.covers[2] = '/art/2.jpg';
        expect(await cache.pathFor(inAlbum(1, 7)), isNull);
        expect(await cache.pathFor(inAlbum(2, 7)), '/art/2.jpg');
        // E a partir daí o álbum tem capa.
        expect(cache.peek(inAlbum(3, 7)), '/art/2.jpg');
        expect(source.calls, [1, 2]);
      },
    );

    test('capa personalizada vale na hora e não consulta o sistema', () async {
      final t = inAlbum(1, 7, cover: '/covers/minha.jpg');
      expect(cache.peek(t), '/covers/minha.jpg');
      expect(await cache.pathFor(t), '/covers/minha.jpg');
      expect(source.calls, isEmpty);
    });

    test('prefetch deixa a capa pronta antes de alguém pedir', () async {
      source.covers[5] = '/art/5.jpg';
      final t = inAlbum(5, 9);
      cache.prefetch(t);
      await cache.pathFor(t);
      expect(cache.peek(t), '/art/5.jpg');
      expect(source.calls, [5]);
    });
  });

  group('Pré-carregamento da próxima capa', () {
    test('o player pede a capa da próxima música da fila', () async {
      final art = RecordingArtwork();
      final handler = ResonanceHandler(engine: FakeEngine(), artwork: art);
      addTearDown(handler.dispose);
      final tracks = [for (var i = 1; i <= 3; i++) makeTrack(i)];

      await handler.playQueue(tracks, 0);
      expect(handler.nextTrack?.title, 'Faixa 2');
      expect(art.prefetched, contains('Faixa 2'));

      art.prefetched.clear();
      await handler.skipToNext();
      expect(art.prefetched, contains('Faixa 3'));

      // Última da fila, sem repetir: não há próxima.
      await handler.skipToNext();
      expect(handler.nextTrack, isNull);
    });
  });
}

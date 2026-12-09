import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/library_source.dart';
import 'package:resonance/data/music_scope.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  group('Restrição à pasta Music', () {
    test('aceita Music/ e subpastas', () {
      for (final p in [
        'Music/',
        'Music/Rock/',
        'Music/Rock/Anos 80/',
        'music/',
      ]) {
        expect(
          isInsideMusicFolder(relativePath: p, volume: 'external_primary'),
          isTrue,
          reason: p,
        );
      }
    });

    test('rejeita qualquer outro diretório', () {
      for (final p in [
        'Download/',
        'DCIM/',
        'Documents/',
        'Movies/',
        'Ringtones/',
        'Alarms/',
        'Notifications/',
        'Android/data/com.app/files/',
        'WhatsApp/Media/',
        'Telegram/',
        'Podcasts/',
        'Musica/',
        'MusicBackup/',
        'Download/Music/',
        'Music/../Download/',
        '/Music/',
        '',
        '/',
      ]) {
        expect(
          isInsideMusicFolder(relativePath: p, volume: 'external_primary'),
          isFalse,
          reason: p,
        );
      }
      expect(
        isInsideMusicFolder(relativePath: null, volume: 'external_primary'),
        isFalse,
      );
    });

    test('rejeita volumes que não sejam o interno primário (SD, USB)', () {
      expect(
        isInsideMusicFolder(relativePath: 'Music/', volume: '1A2B-3C4D'),
        isFalse,
      );
      expect(
        isInsideMusicFolder(relativePath: 'Music/', volume: null),
        isFalse,
      );
    });

    test('repositório exclui arquivos de outros diretórios mesmo que a fonte os envie', () async {
      final source = FakeLibrarySource(
        raw: [
          rawTrack(1),
          rawTrack(2, relativePath: 'Music/Rock/'),
          rawTrack(3, relativePath: 'Download/'),
          rawTrack(4, relativePath: 'DCIM/Camera/'),
          rawTrack(5, relativePath: 'WhatsApp/Media/Audio/'),
          rawTrack(6, volume: '1A2B-3C4D'),
          rawTrack(7, relativePath: 'Android/data/x/'),
          rawTrack(8, uri: 'file:///sdcard/Download/a.mp3'),
          rawTrack(9, uri: 'https://exemplo.com/a.mp3'),
        ],
      );
      final tracks = await LibraryRepository(source).load();
      expect(tracks.map((t) => t.id), [1, 2]);
    });
  });

  group('Metadados', () {
    test('lê título, artista, álbum, duração e faixa', () {
      final t = Track.fromMap(
        rawTrack(1, title: 'Música', artist: 'Banda', album: 'Disco'),
      );
      expect(t.title, 'Música');
      expect(t.artist, 'Banda');
      expect(t.album, 'Disco');
      expect(t.duration, const Duration(minutes: 3));
      expect(t.trackNumber, 1);
      expect(t.relativePath, 'Music/');
    });

    test('usa valores padrão para metadados ausentes', () {
      final t = Track.fromMap(
        rawTrack(
          1,
          title: '<unknown>',
          artist: '<unknown>',
          album: null,
          displayName: 'minha musica.flac',
        ),
      );
      expect(t.title, 'minha musica');
      expect(t.artist, unknownArtist);
      expect(t.album, unknownAlbum);
    });

    test('número de faixa com disco (1003) vira 3', () {
      final m = rawTrack(1)..['track'] = 1003;
      expect(Track.fromMap(m).trackNumber, 3);
    });

    test('mapa incompleto é rejeitado e ignorado pelo repositório', () async {
      expect(() => Track.fromMap({'id': 1}), throwsFormatException);
      final source = FakeLibrarySource(
        raw: [
          {'relativePath': 'Music/', 'volume': 'external_primary', 'id': 1},
          rawTrack(2),
        ],
      );
      expect((await LibraryRepository(source).load()).map((t) => t.id), [2]);
    });
  });

  group('AppController', () {
    Future<AppController> build(FakeLibrarySource source) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await PreferencesStore.open();
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      return AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        handler: handler,
        artwork: NoArtwork(),
      );
    }

    test('permissão negada → estado denied e nenhuma consulta', () async {
      final source = FakeLibrarySource(
        raw: [rawTrack(1)],
        granted: false,
        grantOnRequest: false,
      );
      final app = await build(source);
      await app.scan(requestPermission: true);
      expect(app.status, LibraryStatus.denied);
      expect(app.permissionGranted, isFalse);
      expect(app.tracks, isEmpty);
    });

    test('permissão concedida depois → biblioteca carregada', () async {
      final source = FakeLibrarySource(
        raw: [rawTrack(1)],
        granted: false,
        grantOnRequest: true,
      );
      final app = await build(source);
      await app.scan(requestPermission: true);
      expect(app.status, LibraryStatus.ready);
      expect(app.tracks, hasLength(1));
    });

    test('biblioteca vazia e erro de leitura', () async {
      final empty = await build(FakeLibrarySource());
      await empty.scan();
      expect(empty.status, LibraryStatus.empty);

      final source = FakeLibrarySource()
        ..queryError = const LibraryException('falhou');
      final broken = await build(source);
      await broken.scan();
      expect(broken.status, LibraryStatus.error);
      expect(broken.errorMessage, 'falhou');
    });

    test(
      'pesquisa por título/artista/álbum (sem acento) e ordenação',
      () async {
        final source = FakeLibrarySource(
          raw: [
            rawTrack(1, title: 'Zebra', artist: 'Ana', album: 'Beta'),
            rawTrack(2, title: 'Árvore', artist: 'João', album: 'Alfa'),
            rawTrack(3, title: 'Mar', artist: 'Bia', album: 'Gama'),
          ],
        );
        final app = await build(source);
        await app.scan();
        expect(app.visible.map((t) => t.id), [
          2,
          3,
          1,
        ]); // título, "Árvore" < "Mar" < "Zebra"
        app.setSort(SortMode.artist);
        expect(app.visible.map((t) => t.id), [1, 3, 2]);
        app.setSort(SortMode.album);
        expect(app.visible.map((t) => t.id), [2, 1, 3]);
        app.setQuery('joao');
        expect(app.visible.map((t) => t.id), [2]);
        app.setQuery('gama');
        expect(app.visible.map((t) => t.id), [3]);
      },
    );

    test('favoritos persistem ao recriar o app', () async {
      final source = FakeLibrarySource(raw: [rawTrack(1), rawTrack(2)]);
      final app = await build(source);
      await app.scan();
      await app.toggleFavorite(app.tracks.first);
      expect(app.isFavorite(app.tracks.first), isTrue);

      // "Reabre" o app reutilizando o armazenamento já gravado.
      final prefs2 = await PreferencesStore.open();
      final handler2 = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
      );
      addTearDown(handler2.dispose);
      final app2 = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs2,
        handler: handler2,
        artwork: NoArtwork(),
      );
      await app2.init();
      expect(app2.favorites, contains(app.tracks.first.key));
      expect(app2.isFavorite(app2.tracks.last), isFalse);

      await app2.toggleFavorite(app2.tracks.first);
      expect(
        PreferencesStore(await SharedPreferences.getInstance()).readFavorites(),
        isEmpty,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/app_database.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeLibrarySource source;
  late AppController app;
  late FakeEngine engine;
  late AppDatabase db;

  Future<AppController> build() async {
    final prefs = await PreferencesStore.open();
    engine = FakeEngine();
    final handler = ResonanceHandler(
      engine: engine,
      artwork: NoArtwork(),
      persistence: prefs,
    );
    addTearDown(handler.dispose);
    final a = AppController(
      source: source,
      repository: LibraryRepository(source),
      prefs: prefs,
      data: db,
      handler: handler,
      artwork: NoArtwork(),
    );
    await a.init();
    return a;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDb();
    source = FakeLibrarySource(
      raw: [rawTrack(1), rawTrack(2), rawTrack(3), rawTrack(4)],
    );
    app = await build();
  });

  group('Playlists (SQLite)', () {
    test('criar, adicionar sem duplicar, reordenar e remover', () async {
      final p = await app.createPlaylist('  Treino  ');
      expect(p.name, 'Treino');
      expect(
        await app.addToPlaylist(p.id, ['Music/faixa1.mp3', 'Music/faixa3.mp3']),
        2,
      );
      expect(
        await app.addToPlaylist(p.id, ['Music/faixa3.mp3', 'Music/faixa2.mp3']),
        1,
      );
      expect(app.tracksOf(app.playlistById(p.id)!).map((t) => t.id), [1, 3, 2]);

      await app.movePlaylistItem(p.id, 0, 2);
      expect(app.tracksOf(app.playlistById(p.id)!).map((t) => t.id), [3, 2, 1]);

      await app.removeFromPlaylist(p.id, 'Music/faixa2.mp3');
      expect(app.tracksOf(app.playlistById(p.id)!).map((t) => t.id), [3, 1]);
    });

    test('persistem no banco e sobrevivem à reabertura', () async {
      final p = await app.createPlaylist('Noite');
      await app.addToPlaylist(p.id, ['Music/faixa4.mp3']);
      await app.renamePlaylist(p.id, 'Madrugada');

      expect((await db.loadAll()).playlists.single.name, 'Madrugada');

      final reopened = await build();
      expect(reopened.playlists.single.name, 'Madrugada');
      expect(reopened.tracksOf(reopened.playlists.single).single.id, 4);
    });

    test(
      'faixa removida da pasta some da lista, mas continua no banco',
      () async {
        final p = await app.createPlaylist(
          'Mix',
          keys: ['Music/faixa1.mp3', 'Music/faixa2.mp3'],
        );
        source.raw = [rawTrack(1)];
        await app.scan();
        expect(app.tracksOf(app.playlistById(p.id)!).map((t) => t.id), [1]);
        expect(app.playlistById(p.id)!.keys, hasLength(2));
      },
    );

    test('excluir playlist não mexe nas músicas', () async {
      final p = await app.createPlaylist('Temp', keys: ['Music/faixa1.mp3']);
      await app.deletePlaylist(p.id);
      expect(app.playlists, isEmpty);
      expect(app.tracks, hasLength(4));
    });

    test('JSON corrompido não derruba o app', () async {
      SharedPreferences.setMockInitialValues({
        'playlists': '{{ruim',
        'trackEdits': '[1,2',
      });
      final reopened = await build();
      expect(reopened.playlists, isEmpty);
      expect(reopened.edits, isEmpty);
    });
  });

  group('Edição de informações', () {
    test(
      'sobrepõe título, artista, álbum, ano, faixa e capa sem mexer na chave',
      () async {
        const key = 'Music/faixa1.mp3';
        await app.saveEdit(
          key,
          const TrackEdit(
            title: 'Novo título',
            artist: 'Outro',
            album: 'Disco',
            year: 1999,
            trackNumber: 7,
            coverPath: '/x/c.jpg',
          ),
        );
        final t = app.trackByKey(key)!;
        expect(t.title, 'Novo título');
        expect(t.artist, 'Outro');
        expect(t.album, 'Disco');
        expect(t.year, 1999);
        expect(t.trackNumber, 7);
        expect(t.coverPath, '/x/c.jpg');
        expect(t.key, key);
        expect(app.baseOf(key)!.title, 'Faixa 1'); // original preservado
      },
    );

    test('busca e ordenação usam os valores editados', () async {
      await app.saveEdit('Music/faixa4.mp3', const TrackEdit(title: 'Aurora'));
      app.setQuery('aurora');
      expect(app.visible.map((t) => t.id), [4]);
      app.setQuery('');
      expect(app.visible.first.title, 'Aurora');
    });

    test(
      'persiste, restaura o original e atualiza a fila em reprodução',
      () async {
        const key = 'Music/faixa2.mp3';
        await app.playList(app.tracks, 1);
        await app.saveEdit(key, const TrackEdit(title: 'Editada'));
        expect(app.handler.mediaItem.value!.title, 'Editada');
        expect(app.handler.queue.value[1].title, 'Editada');

        final reopened = await build();
        expect(reopened.trackByKey(key)!.title, 'Editada');

        await reopened.resetEdit(key);
        expect(reopened.trackByKey(key)!.title, 'Faixa 2');
        expect(reopened.edits, isEmpty);
      },
    );

    test('favoritos e playlists continuam valendo após editar', () async {
      const key = 'Music/faixa3.mp3';
      await app.toggleFavorite(app.trackByKey(key)!);
      final p = await app.createPlaylist('X', keys: [key]);
      await app.saveEdit(key, const TrackEdit(title: 'Zzz'));
      expect(app.isFavorite(app.trackByKey(key)!), isTrue);
      expect(app.tracksOf(app.playlistById(p.id)!).single.title, 'Zzz');
    });

    test('TrackEdit vazio não altera a faixa', () {
      const e = TrackEdit();
      expect(e.isEmpty, isTrue);
      final t = makeTrack(9);
      expect(identical(e.applyTo(t), t), isTrue);
    });
  });
}

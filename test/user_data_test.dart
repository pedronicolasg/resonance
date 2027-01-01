import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/app_database.dart';
import 'package:resonance/data/legacy_migration.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/user_data.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

Playlist pl(String id, String name, List<String> keys, [int created = 1]) =>
    Playlist(id: id, name: name, keys: keys, createdMs: created);

void main() {
  group('Banco SQLite', () {
    late AppDatabase db;
    setUp(() async => db = await openTestDb());

    test('bubbles: várias por faixa, na ordem; lista vazia apaga', () async {
      SavedBubble bubble(String name, int start) => SavedBubble(
        name: name,
        region: LoopRegion(
          start: Duration(seconds: start),
          end: Duration(seconds: start + 10),
          transition: LoopTransition.pause,
        ),
      );
      final list = [bubble('Refrão', 40), bubble('Solo', 5)];
      await db.saveBubbles('Music/1.mp3', list);
      expect((await db.loadAll()).bubbles, {'Music/1.mp3': list});

      await db.saveBubbles('Music/1.mp3', [list[1]]);
      expect((await db.loadAll()).bubbles['Music/1.mp3'], [list[1]]);
      await db.saveBubbles('Music/1.mp3', const []);
      expect((await db.loadAll()).isEmpty, isTrue);
    });

    test('o trecho único da versão 2 vira a "Bubble 1"', () async {
      final dir = await Directory.systemTemp.createTemp('resonance_v2');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/dados.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE loops(
                track_key TEXT PRIMARY KEY,
                start_ms INTEGER NOT NULL,
                end_ms INTEGER NOT NULL,
                transition TEXT NOT NULL,
                fade_ms INTEGER NOT NULL
              )''');
            await db.insert('loops', {
              'track_key': 'Music/1.mp3',
              'start_ms': 1000,
              'end_ms': 9000,
              'transition': 'dip',
              'fade_ms': 500,
            });
          },
        ),
      );
      await old.close();

      final upgraded = await AppDatabase.open(databaseFactoryFfi, path);
      addTearDown(upgraded.close);
      final bubble = (await upgraded.loadBubbles())['Music/1.mp3']!;
      expect(bubble.single.name, 'Bubble 1');
      expect(bubble.single.region.end, const Duration(seconds: 9));
      expect(bubble.single.region.transition, LoopTransition.dip);
    });

    test('começa vazio', () async {
      expect((await db.loadAll()).isEmpty, isTrue);
    });

    test('playlists: ordem, nomes e faixas voltam como foram gravadas', () async {
      await db.savePlaylists([
        pl('a', 'Treino', ['Music/1.mp3', 'Music/2.mp3', 'Music/3.mp3']),
        pl('b', 'Calma', ['Music/9.mp3']),
      ]);
      var got = (await db.loadAll()).playlists;
      expect(got.map((p) => p.name), ['Treino', 'Calma']);
      expect(got.first.keys, ['Music/1.mp3', 'Music/2.mp3', 'Music/3.mp3']);

      // Renomear, reordenar faixas, trocar a ordem das playlists e apagar uma.
      await db.savePlaylists([
        pl('b', 'Calma 2', ['Music/9.mp3', 'Music/1.mp3']),
        pl('a', 'Treino', ['Music/3.mp3', 'Music/1.mp3']),
        pl('c', 'Nova', []),
      ]);
      got = (await db.loadAll()).playlists;
      expect(got.map((p) => '${p.id}:${p.name}:${p.keys}'), [
        'b:Calma 2:[Music/9.mp3, Music/1.mp3]',
        'a:Treino:[Music/3.mp3, Music/1.mp3]',
        'c:Nova:[]',
      ]);

      await db.savePlaylists([pl('c', 'Nova', [])]);
      expect((await db.loadAll()).playlists.map((p) => p.id), ['c']);
      // As faixas das apagadas saem junto (sem linhas órfãs).
      final again = await db.loadAll();
      expect(again.playlists.single.keys, isEmpty);
    });

    test('contadores, favoritas, edições e letras', () async {
      await db.saveStat('Music/1.mp3', const PlayStat(plays: 2, lastMs: 50));
      await db.saveStat('Music/1.mp3', const PlayStat(plays: 3, lastMs: 90));
      await db.setFavorite('Music/1.mp3', true);
      await db.setFavorite('Music/2.mp3', true);
      await db.setFavorite('Music/2.mp3', false);
      await db.saveEdit(
        'Music/1.mp3',
        const TrackEdit(title: 'Novo', year: 1999, coverPath: '/c/x.jpg'),
      );
      await db.saveEdit('Music/3.mp3', const TrackEdit(artist: 'Ana'));
      await db.saveEdit('Music/3.mp3', const TrackEdit()); // vazio apaga
      await db.saveLyrics('Music/1.mp3', '[00:01.00]oi');

      final d = await db.loadAll();
      expect(d.stats['Music/1.mp3']!.plays, 3);
      expect(d.stats['Music/1.mp3']!.lastMs, 90);
      expect(d.favorites, {'Music/1.mp3'});
      expect(d.edits.keys, ['Music/1.mp3']);
      expect(d.edits['Music/1.mp3']!.title, 'Novo');
      expect(d.edits['Music/1.mp3']!.year, 1999);
      expect(d.edits['Music/1.mp3']!.coverPath, '/c/x.jpg');
      expect(d.edits['Music/1.mp3']!.artist, isNull);
      expect(d.lyrics['Music/1.mp3'], contains('oi'));

      await db.saveLyrics('Music/1.mp3', '  ');
      expect((await db.loadAll()).lyrics, isEmpty);
    });

    test('replaceAll deixa o banco exatamente como o conteúdo novo', () async {
      await db.savePlaylists([
        pl('a', 'Velha', ['Music/1.mp3']),
      ]);
      await db.setFavorite('Music/1.mp3', true);
      await db.saveStat('Music/1.mp3', const PlayStat(plays: 9, lastMs: 1));
      await db.saveLyrics('Music/1.mp3', 'texto');

      await db.replaceAll(
        UserData(
          playlists: [
            pl('n', 'Nova', ['Music/2.mp3']),
          ],
          favorites: const {'Music/2.mp3'},
          stats: const {'Music/2.mp3': PlayStat(plays: 1, lastMs: 5)},
        ),
      );
      final d = await db.loadAll();
      expect(d.playlists.map((p) => p.name), ['Nova']);
      expect(d.favorites, {'Music/2.mp3'});
      expect(d.stats.keys, ['Music/2.mp3']);
      expect(d.lyrics, isEmpty);

      // Depois do replaceAll, gravar de novo só mexe no que mudou.
      await db.savePlaylists([
        pl('n', 'Nova', ['Music/2.mp3', 'Music/3.mp3']),
      ]);
      expect((await db.loadAll()).playlists.single.keys, [
        'Music/2.mp3',
        'Music/3.mp3',
      ]);
    });
  });

  group('Migração do formato antigo', () {
    final legacy = <String, Object>{
      'playlists': jsonEncode([
        {
          'id': 'p1',
          'name': 'Treino',
          'keys': ['Music/a.mp3', 'Music/b.mp3'],
          'createdMs': 10,
        },
        {'id': 'p2', 'name': 'Calma', 'keys': <String>[], 'createdMs': 20},
      ]),
      'playStats': jsonEncode({
        'Music/a.mp3': {'plays': 4, 'lastMs': 400},
      }),
      'favorites': ['Music/b.mp3'],
      'trackEdits': jsonEncode({
        'Music/a.mp3': {'title': 'Editada', 'coverPath': '/covers/c.jpg'},
      }),
      'lyrics': jsonEncode({'Music/a.mp3': 'letra antiga'}),
      'volume': 0.5, // ajuste: continua em shared_preferences
    };

    Future<PreferencesStore> prefsWith(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues({...values});
      return PreferencesStore.open();
    }

    test('leva tudo para o SQLite e apaga o formato antigo', () async {
      final prefs = await prefsWith(legacy);
      final db = await openTestDb();

      expect(await migrateLegacyData(prefs, db), isTrue);

      final d = await db.loadAll();
      expect(
        d.playlists.map((p) => '${p.id}:${p.name}:${p.keys}:${p.createdMs}'),
        ['p1:Treino:[Music/a.mp3, Music/b.mp3]:10', 'p2:Calma:[]:20'],
      );
      expect(d.stats['Music/a.mp3']!.plays, 4);
      expect(d.stats['Music/a.mp3']!.lastMs, 400);
      expect(d.favorites, {'Music/b.mp3'});
      expect(d.edits['Music/a.mp3']!.title, 'Editada');
      expect(d.edits['Music/a.mp3']!.coverPath, '/covers/c.jpg');
      expect(d.lyrics['Music/a.mp3'], 'letra antiga');

      final raw = await SharedPreferences.getInstance();
      for (final k in [
        'playlists',
        'playStats',
        'favorites',
        'trackEdits',
        'lyrics',
      ]) {
        expect(raw.containsKey(k), isFalse, reason: k);
      }
      expect(raw.getDouble('volume'), 0.5);

      // Nada mais a migrar, e o banco não muda.
      expect(await migrateLegacyData(prefs, db), isFalse);
      expect((await db.loadAll()).playlists, hasLength(2));
    });

    test('se for interrompida, repetir não duplica nada', () async {
      final prefs = await prefsWith(legacy);
      final db = await openTestDb();
      await db.merge(
        prefs.readLegacyData()!,
      ); // "caiu" antes de apagar o antigo
      expect(await migrateLegacyData(prefs, db), isTrue);
      final d = await db.loadAll();
      expect(d.playlists, hasLength(2));
      expect(d.playlists.first.keys, ['Music/a.mp3', 'Music/b.mp3']);
      expect(d.favorites, hasLength(1));
    });

    test('JSON corrompido é descartado sem derrubar a migração', () async {
      final prefs = await prefsWith({
        'playlists': '{{ruim',
        'playStats': '[1,2',
        'favorites': ['Music/x.mp3'],
      });
      final db = await openTestDb();
      expect(await migrateLegacyData(prefs, db), isTrue);
      final d = await db.loadAll();
      expect(d.playlists, isEmpty);
      expect(d.stats, isEmpty);
      expect(d.favorites, {'Music/x.mp3'});
      expect(
        (await SharedPreferences.getInstance()).containsKey('playlists'),
        isFalse,
      );
    });

    test('o app migra sozinho ao abrir pela primeira vez', () async {
      final prefs = await prefsWith(legacy);
      final db = await openTestDb();
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      final source = FakeLibrarySource(raw: [rawTrack(1)]);
      final app = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: db,
        handler: handler,
        artwork: NoArtwork(),
      );
      await app.init();

      expect(app.playlists.map((p) => p.name), ['Treino', 'Calma']);
      expect(app.stats['Music/a.mp3']!.plays, 4);
      expect(app.favorites, {'Music/b.mp3'});
      expect(app.edits['Music/a.mp3']!.title, 'Editada');
      expect(app.lyricsText('Music/a.mp3'), 'letra antiga');
      expect(
        (await SharedPreferences.getInstance()).containsKey('playStats'),
        isFalse,
      );
      expect((await db.loadAll()).playlists, hasLength(2));
    });
  });
}

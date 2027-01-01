import 'package:flutter/foundation.dart' show listEquals;
import 'package:sqflite/sqflite.dart';

import 'models.dart';
import 'user_data.dart';

/// O que o app precisa guardar do usuário. A implementação real é o SQLite
/// ([AppDatabase]); os testes de interface usam uma versão em memória.
abstract class UserStore {
  Future<UserData> loadAll();

  /// Grava a lista inteira de playlists (ordem, nomes e faixas).
  Future<void> savePlaylists(List<Playlist> list);
  Future<void> setFavorite(String key, bool on);
  Future<void> addFavorites(Iterable<String> keys);
  Future<void> saveStat(String key, PlayStat stat);

  /// [edit] vazio ou nulo apaga a edição.
  Future<void> saveEdit(String key, TrackEdit? edit);

  /// [text] vazio ou nulo apaga a letra.
  Future<void> saveLyrics(String key, String? text);

  /// Grava a lista de bubbles salvas da faixa (vazia apaga).
  Future<void> saveBubbles(String key, List<SavedBubble> list);

  /// Troca TUDO pelo conteúdo de [data].
  Future<void> replaceAll(UserData data);

  /// Soma [data] ao que já existe, sem apagar nada.
  Future<void> merge(UserData data);
  Future<void> close();
}

/// Banco SQLite do app (celular e computador): playlists, favoritas, contadores
/// de reprodução, edições de metadados, letras e bubbles salvas. Os ajustes simples (volume,
/// equalizador, janela…) continuam em `shared_preferences`.
///
/// Os arquivos de áudio nunca entram aqui: as faixas são sempre identificadas
/// pela `Track.key` (`Music/Pasta/arquivo.mp3`).
class AppDatabase implements UserStore {
  AppDatabase._(this._db);
  final Database _db;

  static const schemaVersion = 3;

  /// Abre (ou cria) o banco em [path]. Use [inMemoryDatabasePath] nos testes.
  static Future<AppDatabase> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: path != inMemoryDatabasePath,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => _create(db),
        onUpgrade: (db, from, _) async {
          if (from < 3) await _addBubbles(db, from);
        },
      ),
    );
    return AppDatabase._(db);
  }

  /// Bubbles salvas (desde a versão 3).
  static const _bubblesTable = '''
      CREATE TABLE bubbles(
        track_key TEXT NOT NULL,
        position INTEGER NOT NULL,
        name TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER NOT NULL,
        transition TEXT NOT NULL,
        fade_ms INTEGER NOT NULL,
        PRIMARY KEY(track_key, position)
      )''';

  /// A versão 2 guardava um trecho só por faixa (`loops`): vira a "Bubble 1".
  static Future<void> _addBubbles(Database db, int from) async {
    await db.execute(_bubblesTable);
    if (from != 2) return;
    await db.execute('''
      INSERT INTO bubbles
      SELECT track_key, 0, 'Bubble 1', start_ms, end_ms, transition, fade_ms
      FROM loops''');
    await db.execute('DROP TABLE loops');
  }

  static Future<void> _create(Database db) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE playlists(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_ms INTEGER NOT NULL,
        position INTEGER NOT NULL
      )''');
    batch.execute('''
      CREATE TABLE playlist_tracks(
        playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        track_key TEXT NOT NULL,
        PRIMARY KEY(playlist_id, position)
      )''');
    batch.execute('CREATE TABLE favorites(track_key TEXT PRIMARY KEY)');
    batch.execute('''
      CREATE TABLE play_stats(
        track_key TEXT PRIMARY KEY,
        plays INTEGER NOT NULL,
        last_ms INTEGER NOT NULL
      )''');
    batch.execute('''
      CREATE TABLE track_edits(
        track_key TEXT PRIMARY KEY,
        title TEXT,
        artist TEXT,
        album TEXT,
        year INTEGER,
        track_number INTEGER,
        cover_path TEXT
      )''');
    batch.execute('''
      CREATE TABLE lyrics(
        track_key TEXT PRIMARY KEY,
        body TEXT NOT NULL
      )''');
    batch.execute(_bubblesTable);
    await batch.commit(noResult: true);
  }

  @override
  Future<void> close() => _db.close();

  // -------------------------------------------------------------------- leitura

  @override
  Future<UserData> loadAll() async {
    final playlists = await _loadPlaylists();
    _remember(playlists);
    return UserData(
      playlists: playlists,
      favorites: {
        for (final r in await _db.query('favorites')) r['track_key'] as String,
      },
      stats: {
        for (final r in await _db.query('play_stats'))
          r['track_key'] as String: PlayStat(
            plays: r['plays'] as int,
            lastMs: r['last_ms'] as int,
          ),
      },
      edits: {
        for (final r in await _db.query('track_edits'))
          r['track_key'] as String: TrackEdit(
            title: r['title'] as String?,
            artist: r['artist'] as String?,
            album: r['album'] as String?,
            year: r['year'] as int?,
            trackNumber: r['track_number'] as int?,
            coverPath: r['cover_path'] as String?,
          ),
      },
      lyrics: {
        for (final r in await _db.query('lyrics'))
          r['track_key'] as String: r['body'] as String,
      },
      bubbles: await loadBubbles(),
    );
  }

  Future<Map<String, List<SavedBubble>>> loadBubbles() async {
    final map = <String, List<SavedBubble>>{};
    for (final r in await _db.query(
      'bubbles',
      orderBy: 'track_key, position',
    )) {
      (map[r['track_key'] as String] ??= []).add(
        SavedBubble.fromJson({
          'name': r['name'],
          'startMs': r['start_ms'],
          'endMs': r['end_ms'],
          'transition': r['transition'],
          'fadeMs': r['fade_ms'],
        }),
      );
    }
    return map;
  }

  Future<List<Playlist>> _loadPlaylists() async {
    final rows = await _db.query('playlists', orderBy: 'position');
    final keys = <String, List<String>>{};
    for (final r in await _db.query(
      'playlist_tracks',
      orderBy: 'playlist_id, position',
    )) {
      (keys[r['playlist_id'] as String] ??= []).add(r['track_key'] as String);
    }
    return [
      for (final r in rows)
        Playlist(
          id: r['id'] as String,
          name: r['name'] as String,
          createdMs: r['created_ms'] as int,
          keys: keys[r['id'] as String] ?? const [],
        ),
    ];
  }

  // ------------------------------------------------------------------ playlists

  /// Como cada playlist está gravada, para regravar só as que mudaram.
  Map<String, _Saved> _saved = {};

  void _remember(List<Playlist> list) {
    _saved = {
      for (final (i, p) in list.indexed)
        p.id: _Saved(p.name, p.createdMs, i, p.keys),
    };
  }

  /// Grava a lista inteira de playlists (ordem, nomes e faixas), mexendo só no
  /// que mudou desde a última gravação.
  @override
  Future<void> savePlaylists(List<Playlist> list) async {
    final next = {
      for (final (i, p) in list.indexed)
        p.id: _Saved(p.name, p.createdMs, i, p.keys),
    };
    await _db.transaction((txn) async {
      final ids = {for (final p in list) p.id};
      for (final r in await txn.query('playlists', columns: ['id'])) {
        final id = r['id'] as String;
        if (!ids.contains(id)) {
          await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
        }
      }
      final batch = txn.batch();
      for (final (i, p) in list.indexed) {
        if (_saved[p.id] == next[p.id]) continue;
        _writePlaylist(batch, p, i);
      }
      await batch.commit(noResult: true);
    });
    _saved = next;
  }

  static void _writePlaylist(Batch batch, Playlist p, int position) {
    batch.insert('playlists', {
      'id': p.id,
      'name': p.name,
      'created_ms': p.createdMs,
      'position': position,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    batch.update(
      'playlists',
      {'name': p.name, 'created_ms': p.createdMs, 'position': position},
      where: 'id = ?',
      whereArgs: [p.id],
    );
    batch.delete(
      'playlist_tracks',
      where: 'playlist_id = ?',
      whereArgs: [p.id],
    );
    for (final (i, key) in p.keys.indexed) {
      batch.insert('playlist_tracks', {
        'playlist_id': p.id,
        'position': i,
        'track_key': key,
      });
    }
  }

  // ----------------------------------------------------------- itens avulsos

  @override
  Future<void> setFavorite(String key, bool on) => on
      ? _db.insert('favorites', {
          'track_key': key,
        }, conflictAlgorithm: ConflictAlgorithm.ignore)
      : _db.delete('favorites', where: 'track_key = ?', whereArgs: [key]);

  @override
  Future<void> addFavorites(Iterable<String> keys) async {
    final batch = _db.batch();
    for (final k in keys) {
      batch.insert('favorites', {
        'track_key': k,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> saveStat(String key, PlayStat stat) => _db.insert('play_stats', {
    'track_key': key,
    'plays': stat.plays,
    'last_ms': stat.lastMs,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// [edit] vazio ou nulo apaga a edição.
  @override
  Future<void> saveEdit(String key, TrackEdit? edit) =>
      edit == null || edit.isEmpty
      ? _db.delete('track_edits', where: 'track_key = ?', whereArgs: [key])
      : _db.insert(
          'track_edits',
          _editRow(key, edit),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

  static Map<String, Object?> _editRow(String key, TrackEdit e) => {
    'track_key': key,
    'title': e.title,
    'artist': e.artist,
    'album': e.album,
    'year': e.year,
    'track_number': e.trackNumber,
    'cover_path': e.coverPath,
  };

  /// [text] vazio ou nulo apaga a letra.
  @override
  Future<void> saveLyrics(String key, String? text) =>
      text == null || text.trim().isEmpty
      ? _db.delete('lyrics', where: 'track_key = ?', whereArgs: [key])
      : _db.insert('lyrics', {
          'track_key': key,
          'body': text,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> saveBubbles(String key, List<SavedBubble> list) =>
      _db.transaction((txn) async {
        await txn.delete('bubbles', where: 'track_key = ?', whereArgs: [key]);
        final batch = txn.batch();
        _writeBubbles(batch, key, list);
        await batch.commit(noResult: true);
      });

  static void _writeBubbles(Batch batch, String key, List<SavedBubble> list) {
    for (final (i, b) in list.indexed) {
      batch.insert('bubbles', {
        'track_key': key,
        'position': i,
        'name': b.name,
        'start_ms': b.region.start.inMilliseconds,
        'end_ms': b.region.end.inMilliseconds,
        'transition': b.region.transition.name,
        'fade_ms': b.region.fade.inMilliseconds,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  // ---------------------------------------------------------- escrita em bloco

  /// Troca TUDO pelo conteúdo de [data] (sincronização: o destino fica igual à origem).
  @override
  Future<void> replaceAll(UserData data) async {
    await _db.transaction((txn) async {
      for (final table in const [
        'playlist_tracks',
        'playlists',
        'favorites',
        'play_stats',
        'track_edits',
        'lyrics',
        'bubbles',
      ]) {
        await txn.delete(table);
      }
      final batch = txn.batch();
      _insertAll(batch, data);
      await batch.commit(noResult: true);
    });
    _remember(data.playlists);
  }

  /// Soma [data] ao que já existe, sem apagar nada (migração do formato antigo;
  /// pode ser repetida sem duplicar).
  @override
  Future<void> merge(UserData data) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      _insertAll(batch, data);
      await batch.commit(noResult: true);
    });
    _remember(await _loadPlaylists());
  }

  static void _insertAll(Batch batch, UserData data) {
    for (final (i, p) in data.playlists.indexed) {
      _writePlaylist(batch, p, i);
    }
    for (final k in data.favorites) {
      batch.insert('favorites', {
        'track_key': k,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    for (final e in data.stats.entries) {
      batch.insert('play_stats', {
        'track_key': e.key,
        'plays': e.value.plays,
        'last_ms': e.value.lastMs,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    for (final e in data.edits.entries) {
      if (e.value.isEmpty) continue;
      batch.insert(
        'track_edits',
        _editRow(e.key, e.value),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    for (final e in data.lyrics.entries) {
      if (e.value.trim().isEmpty) continue;
      batch.insert('lyrics', {
        'track_key': e.key,
        'body': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    for (final e in data.bubbles.entries) {
      _writeBubbles(batch, e.key, e.value);
    }
  }
}

class _Saved {
  _Saved(this.name, this.createdMs, this.position, List<String> keys)
    : keys = List.of(keys);
  final String name;
  final int createdMs;
  final int position;
  final List<String> keys;

  @override
  bool operator ==(Object other) =>
      other is _Saved &&
      other.name == name &&
      other.createdMs == createdMs &&
      other.position == position &&
      listEquals(other.keys, keys);

  @override
  int get hashCode => Object.hash(name, createdMs, position, keys.length);
}

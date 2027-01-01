import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' show AudioServiceShuffleMode;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as pth;

import '../core/formatters.dart';
import '../core/lyrics.dart';
import '../data/app_database.dart';
import '../data/artwork_cache.dart';
import '../data/collections.dart';
import '../data/legacy_migration.dart';
import '../data/library_repository.dart';
import '../data/library_source.dart';
import '../data/models.dart';
import '../data/preferences_store.dart';
import '../data/track.dart';
import '../data/user_data.dart';
import '../downloads/download_manager.dart';
import '../downloads/downloaded_library.dart';
import '../player/resonance_handler.dart';
import '../sync/sync_inbox.dart';
import '../sync/sync_protocol.dart';
import 'browse_tree.dart';

enum LibraryStatus { loading, ready, empty, denied, error }

enum SortMode { title, artist, album }

/// Listas automáticas, geradas pelo uso (não editáveis).
enum AutoList { favorites, recentlyAdded, mostPlayed, recentlyPlayed }

class AppController extends ChangeNotifier implements SyncLibrary {
  AppController({
    required this.source,
    required this.repository,
    required this.prefs,
    required this.data,
    required this.handler,
    required this.artwork,
    this.downloads,
    this.syncInbox,
    this.coversDir,
  }) {
    final manager = downloads;
    if (manager == null) return;
    final covers = manager.coverDir;
    if (covers != null) {
      repository.downloaded = () => scanDownloads(manager.dir, covers);
    }
    manager.onDownloaded = (key, playlistId) async {
      if (playlistId != null && playlistById(playlistId) != null) {
        await addToPlaylist(playlistId, [key]);
      }
      await scan();
    };
    // Baixando em segundo plano, remover o app dos recentes não derruba o download.
    handler.keepAlive = () => manager.busy;
    manager.addListener(_onDownloadChange);
  }

  DownloadStatus _lastDownload = DownloadStatus.idle;

  /// Avisa o usuário quando um download termina, já que ele pode estar em outra tela.
  void _onDownloadChange() {
    final manager = downloads;
    if (manager == null || manager.status == _lastDownload) return;
    _lastDownload = manager.status;
    switch (manager.status) {
      case DownloadStatus.done:
        notice(manager.statusText);
      case DownloadStatus.failed:
        notice('Download não concluído: ${manager.statusText}');
      default:
        break;
    }
  }

  /// "Baixar para ouvir offline"; null onde não existe (computador, testes).
  final DownloadManager? downloads;

  /// Sincronização com o computador por USB (só no celular).
  final SyncInbox? syncInbox;

  /// Pasta das capas personalizadas deste aparelho (as edições apontam para cá).
  @override
  final String? coversDir;

  /// Avisos curtos para o usuário (mostrados em uma barra no rodapé).
  Stream<String> get notices => _notices.stream;
  final _notices = StreamController<String>.broadcast();
  @override
  void notice(String message) {
    if (!_disposed) _notices.add(message);
  }

  final LibrarySource source;
  final LibraryRepository repository;
  final PreferencesStore prefs;

  /// Playlists, favoritas, contadores, edições e letras (SQLite).
  final UserStore data;
  final ResonanceHandler handler;
  final ArtworkProvider artwork;

  LibraryStatus status = LibraryStatus.loading;
  String? errorMessage;

  /// Faixas com as edições do usuário já aplicadas.
  @override
  List<Track> tracks = const [];
  List<Track> _base = const [];
  Map<String, TrackEdit> edits = {};

  String query = '';
  SortMode sort = SortMode.title;
  bool favoritesOnly = false;
  Set<String> favorites = {};
  List<Playlist> playlists = [];
  Map<String, PlayStat> stats = {};
  DateTime? lastScan;
  bool permissionGranted = false;
  String manufacturer = '';
  bool _scanning = false;
  bool _rescan = false;
  bool _restored = false;
  DateTime _lastAutoScan = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _changeTimer;
  bool _disposed = false;

  // ajustes de reprodução
  int crossfadeSec = 0;
  bool gapless = true;
  AudioFx fx = const AudioFx();
  bool coverColors = true;
  bool visualizer = true;
  Map<String, String> _lyrics = {};
  Map<String, List<SavedBubble>> _bubbles = {};
  final Map<String, Lyrics> _lyricsParsed = {};

  List<TrackGroup>? _albums;
  List<TrackGroup>? _artists;

  Future<void> init() async {
    // Formato antigo (JSON em shared_preferences) vira SQLite e é apagado.
    await migrateLegacyData(prefs, data);
    final saved = await data.loadAll();
    favorites = Set.of(saved.favorites);
    playlists = List.of(saved.playlists);
    edits = Map.of(saved.edits);
    stats = Map.of(saved.stats);
    _lyrics = Map.of(saved.lyrics);
    _bubbles = Map.of(saved.bubbles);
    _syncRevision = prefs.readSyncRevision();
    lastScan = prefs.readLastScan();
    keepPlaying = prefs.readKeepPlaying();
    handler.keepPlayingWhenClosed = keepPlaying;
    crossfadeSec = prefs.readCrossfade();
    gapless = prefs.readGapless();
    fx = prefs.readAudioFx();
    coverColors = prefs.readCoverColors();
    visualizer = prefs.readVisualizer();
    handler.gapless = gapless;
    handler.crossfade = Duration(seconds: crossfadeSec);
    unawaited(handler.setSpeed(prefs.readSpeed()));
    unawaited(handler.setVolume(prefs.readVolume()));
    unawaited(handler.applyEffects(fx));
    final modes = prefs.readModes();
    handler.applyModes(shuffle: modes.shuffle, repeat: modes.repeat);

    handler.onTrackPlayed = _onPlayed;
    final tree = BrowseTree(this);
    handler.browseChildren = tree.children;
    handler.browsePlay = tree.play;
    source.eventHandler = _onNativeEvent;
    _watchWidget();

    notifyListeners();
    try {
      manufacturer = await source.manufacturer();
    } catch (_) {}
    await _publishSyncState(firstRun: true);
    await scan(requestPermission: true);
    await importSync();
    final action = await source.takeLaunchAction();
    if (action != null) await runLaunchAction(action);
  }

  /// Nova verificação da pasta Music (sob demanda, ao abrir, ao voltar ao app
  /// e quando o Android avisa que a mídia mudou).
  @override
  Future<void> scan({bool requestPermission = false}) async {
    if (_scanning) {
      _rescan = true; // algo pode ter mudado durante a leitura: lê de novo ao terminar
      return;
    }
    _scanning = true;
    status = LibraryStatus.loading;
    notifyListeners();
    try {
      var granted = await source.hasPermission();
      if (requestPermission) granted = await source.requestPermission();
      permissionGranted = granted;
      if (!granted) {
        status = LibraryStatus.denied;
        return;
      }
      _base = await repository.load();
      _applyEdits();
      unawaited(_publishSyncState());
      lastScan = DateTime.now();
      _lastAutoScan = lastScan!;
      await prefs.saveLastScan(lastScan!);
      status = tracks.isEmpty ? LibraryStatus.empty : LibraryStatus.ready;
      errorMessage = null;
      await _restorePlayback();
    } on LibraryException catch (e) {
      status = LibraryStatus.error;
      errorMessage = e.message;
    } catch (e) {
      status = LibraryStatus.error;
      errorMessage = 'Não foi possível ler a pasta Music.';
    } finally {
      _scanning = false;
      notifyListeners();
    }
    if (_rescan && !_disposed) {
      _rescan = false;
      await scan();
    }
  }

  /// App voltou ao primeiro plano: atualiza a biblioteca se já faz um tempo.
  Future<void> onResumed() async {
    unawaited(importSync());
    if (_scanning || status == LibraryStatus.loading) return;
    if (DateTime.now().difference(_lastAutoScan) <
        const Duration(seconds: 20)) {
      return;
    }
    _lastAutoScan = DateTime.now();
    await scan();
  }

  void _onNativeEvent(String event) {
    if (event == 'libraryChanged') {
      // Várias notificações seguidas viram uma só verificação.
      _changeTimer?.cancel();
      _changeTimer = Timer(const Duration(seconds: 2), () {
        if (_disposed || _scanning) return;
        if (DateTime.now().difference(_lastAutoScan) <
            const Duration(seconds: 5)) {
          return;
        }
        unawaited(scan());
      });
    } else if (event.startsWith('launch:')) {
      unawaited(runLaunchAction(event.substring(7)));
    }
  }

  /// Atalhos do ícone do app: "shuffle" (tocar aleatório) e "resume" (continuar).
  Future<void> runLaunchAction(String action) async {
    switch (action) {
      case 'shuffle':
        if (tracks.isNotEmpty) await playAll(visible, shuffle: true);
      case 'resume':
        await handler.play();
      case 'sync':
        await importSync();
    }
  }

  void _applyEdits() {
    tracks = [for (final t in _base) edits[t.key]?.applyTo(t) ?? t];
    _albums = null;
    _artists = null;
  }

  Future<void> _restorePlayback() async {
    if (_restored) return;
    _restored = true;
    if (!handler.model.isEmpty) return; // serviço já tem uma sessão ativa
    final snap = prefs.readPlayback();
    if (snap == null) return;
    final byKey = {for (final t in tracks) t.key: t};
    final restored = [
      for (final k in snap.keys)
        if (byKey[k] != null) byKey[k]!,
    ];
    if (restored.isEmpty) return;
    final savedKey = snap.index >= 0 && snap.index < snap.keys.length
        ? snap.keys[snap.index]
        : null;
    final idx = savedKey == null
        ? 0
        : restored.indexWhere((t) => t.key == savedKey);
    await handler.restore(
      tracks: restored,
      index: idx < 0 ? 0 : idx,
      position: snap.position,
      shuffle: snap.shuffle,
      repeat: snap.repeat,
    );
  }

  // ------------------------------------------------------------- listagem

  List<Track> get visible {
    final q = foldText(query.trim());
    final list = tracks.where((t) {
      if (favoritesOnly && !favorites.contains(t.key)) return false;
      if (q.isEmpty) return true;
      return foldText(t.title).contains(q) ||
          foldText(t.artist).contains(q) ||
          foldText(t.album).contains(q);
    }).toList();
    String keyOf(Track t) => foldText(switch (sort) {
      SortMode.title => t.title,
      SortMode.artist => t.artist,
      SortMode.album => t.album,
    });
    list.sort((a, b) {
      final c = keyOf(a).compareTo(keyOf(b));
      return c != 0 ? c : foldText(a.title).compareTo(foldText(b.title));
    });
    return list;
  }

  /// Biblioteca inteira na ordem atual, sem filtros de busca/favoritas (carro, atalhos).
  List<Track> get visibleAll {
    final list = List.of(tracks);
    list.sort((a, b) => foldText(a.title).compareTo(foldText(b.title)));
    return list;
  }

  /// Texto usado para a letra do índice A–Z de uma faixa, conforme a ordenação.
  String sortKeyOf(Track t) => switch (sort) {
    SortMode.title => t.title,
    SortMode.artist => t.artist,
    SortMode.album => t.album,
  };

  List<Track> get favoriteTracks => [
    for (final t in tracks)
      if (favorites.contains(t.key)) t,
  ];

  /// Álbuns e artistas das listagens (sem os "desconhecidos").
  List<TrackGroup> get albums => knownGroups(_allAlbums);
  List<TrackGroup> get artists => knownGroups(_allArtists);

  List<TrackGroup> get _allAlbums => _albums ??= groupAlbums(tracks);
  List<TrackGroup> get _allArtists => _artists ??= groupArtists(tracks);

  TrackGroup? albumNamed(String name) {
    final k = foldText(name);
    for (final g in _allAlbums) {
      if (foldText(g.name) == k) return g;
    }
    return null;
  }

  TrackGroup? artistNamed(String name) {
    final k = foldText(name);
    for (final g in _allArtists) {
      if (foldText(g.name) == k) return g;
    }
    return null;
  }

  Track? trackByKey(String key) {
    for (final t in tracks) {
      if (t.key == key) return t;
    }
    return null;
  }

  void setQuery(String v) {
    query = v;
    notifyListeners();
  }

  void setSort(SortMode m) {
    sort = m;
    notifyListeners();
  }

  void setFavoritesOnly(bool v) {
    favoritesOnly = v;
    notifyListeners();
  }

  // ------------------------------------------------------ listas automáticas

  List<Track> autoTracks(AutoList list, {int limit = 100}) {
    switch (list) {
      case AutoList.favorites:
        return favoriteTracks;
      case AutoList.recentlyAdded:
        final l = [
          for (final t in tracks)
            if (t.dateAdded > 0) t,
        ]..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
        return l.take(limit).toList();
      case AutoList.mostPlayed:
        final l =
            [
              for (final t in tracks)
                if ((stats[t.key]?.plays ?? 0) > 0) t,
            ]..sort((a, b) {
              final c = stats[b.key]!.plays.compareTo(stats[a.key]!.plays);
              return c != 0
                  ? c
                  : stats[b.key]!.lastMs.compareTo(stats[a.key]!.lastMs);
            });
        return l.take(limit).toList();
      case AutoList.recentlyPlayed:
        final l = [
          for (final t in tracks)
            if ((stats[t.key]?.lastMs ?? 0) > 0) t,
        ]..sort((a, b) => stats[b.key]!.lastMs.compareTo(stats[a.key]!.lastMs));
        return l.take(limit).toList();
    }
  }

  static String autoTitle(AutoList l) => switch (l) {
    AutoList.favorites => 'Favoritas',
    AutoList.recentlyAdded => 'Adicionadas recentemente',
    AutoList.mostPlayed => 'Mais tocadas',
    AutoList.recentlyPlayed => 'Tocadas recentemente',
  };

  static String autoEmptyHint(AutoList l) => switch (l) {
    AutoList.favorites => 'Marque músicas com o coração para vê-las aqui.',
    AutoList.recentlyAdded =>
      'Quando novas músicas chegarem à pasta Music, elas aparecem aqui.',
    AutoList.mostPlayed =>
      'Ouça algumas músicas: as que você mais toca aparecem aqui.',
    AutoList.recentlyPlayed =>
      'As últimas músicas que você ouviu aparecem aqui.',
  };

  void _onPlayed(Track t) {
    stats = {
      ...stats,
      t.key: (stats[t.key] ?? const PlayStat()).bump(
        DateTime.now().millisecondsSinceEpoch,
      ),
    };
    notifyListeners();
    unawaited(_saveStat(t.key));
  }

  Future<void> _saveStat(String key) async {
    await data.saveStat(key, stats[key]!);
    await _dataChanged();
  }

  // ------------------------------------------------------------ favoritos

  bool isFavorite(Track t) => favorites.contains(t.key);

  Future<void> toggleFavorite(Track t) async {
    favorites = isFavorite(t)
        ? (Set.of(favorites)..remove(t.key))
        : (Set.of(favorites)..add(t.key));
    notifyListeners();
    await data.setFavorite(t.key, isFavorite(t));
    await _dataChanged();
  }

  Future<void> addFavorites(Iterable<Track> list) async {
    favorites = {...favorites, for (final t in list) t.key};
    notifyListeners();
    await data.addFavorites([for (final t in list) t.key]);
    await _dataChanged();
  }

  // ------------------------------------------------------------ playlists

  Playlist? playlistById(String id) {
    for (final p in playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Faixas da playlist na ordem salva; faixas que sumiram da pasta são ignoradas
  /// (continuam no JSON caso o arquivo volte).
  List<Track> tracksOf(Playlist p) => [
    for (final k in p.keys)
      if (trackByKey(k) != null) trackByKey(k)!,
  ];

  /// Chaves da playlist cujos arquivos não estão mais na pasta Music.
  List<String> missingOf(Playlist p) => [
    for (final k in p.keys)
      if (trackByKey(k) == null) k,
  ];

  Future<Playlist> createPlaylist(
    String name, {
    List<String> keys = const [],
  }) async {
    final p = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'Nova playlist' : name.trim(),
      keys: List.of(keys),
      createdMs: DateTime.now().millisecondsSinceEpoch,
    );
    playlists = [...playlists, p];
    await _savePlaylists();
    return p;
  }

  Future<void> renamePlaylist(String id, String name) => _updatePlaylist(
    id,
    (p) => p.copyWith(name: name.trim().isEmpty ? p.name : name.trim()),
  );

  Future<void> deletePlaylist(String id) async {
    playlists = [
      for (final p in playlists)
        if (p.id != id) p,
    ];
    await _savePlaylists();
  }

  /// Adiciona sem duplicar. Retorna quantas faixas entraram.
  Future<int> addToPlaylist(String id, Iterable<String> keys) async {
    var added = 0;
    await _updatePlaylist(id, (p) {
      final next = List.of(p.keys);
      for (final k in keys) {
        if (!next.contains(k)) {
          next.add(k);
          added++;
        }
      }
      return p.copyWith(keys: next);
    });
    return added;
  }

  Future<void> removeFromPlaylist(String id, String key) => _updatePlaylist(
    id,
    (p) => p.copyWith(
      keys: [
        for (final k in p.keys)
          if (k != key) k,
      ],
    ),
  );

  /// Remove da playlist todas as chaves cujos arquivos sumiram.
  Future<void> removeMissingFromPlaylist(String id) => _updatePlaylist(
    id,
    (p) => p.copyWith(
      keys: [
        for (final k in p.keys)
          if (trackByKey(k) != null) k,
      ],
    ),
  );

  /// [newIndex] já ajustado. Índices relativos às faixas visíveis (as ausentes são mantidas).
  Future<void> movePlaylistItem(String id, int oldIndex, int newIndex) =>
      _updatePlaylist(id, (p) {
        final visibleKeys = [
          for (final k in p.keys)
            if (trackByKey(k) != null) k,
        ];
        if (oldIndex < 0 || oldIndex >= visibleKeys.length) return p;
        final moved = visibleKeys.removeAt(oldIndex);
        visibleKeys.insert(newIndex.clamp(0, visibleKeys.length), moved);
        final missing = [
          for (final k in p.keys)
            if (trackByKey(k) == null) k,
        ];
        return p.copyWith(keys: [...visibleKeys, ...missing]);
      });

  Future<void> _updatePlaylist(
    String id,
    Playlist Function(Playlist) fn,
  ) async {
    playlists = [for (final p in playlists) p.id == id ? fn(p) : p];
    await _savePlaylists();
  }

  Future<void> _savePlaylists() async {
    notifyListeners();
    await data.savePlaylists(playlists);
    await _dataChanged();
  }

  // ------------------------------------------------- sincronização por USB

  int _syncRevision = 0;
  bool _importing = false;

  @override
  int get dataRevision => _syncRevision;

  @override
  UserData get userData => UserData(
    playlists: playlists,
    favorites: favorites,
    stats: stats,
    edits: edits,
    lyrics: _lyrics,
    bubbles: _bubbles,
  );

  /// Avisa que os dados do usuário mudaram (a sincronização compara revisões).
  Future<void> _dataChanged() async {
    _syncRevision++;
    await prefs.saveSyncRevision(_syncRevision);
    await _publishSyncState();
  }

  Future<void> _publishSyncState({bool firstRun = false}) async {
    final inbox = syncInbox;
    if (inbox == null) return;
    if (firstRun && _syncRevision == 0) {
      _syncRevision = 1;
      await prefs.saveSyncRevision(_syncRevision);
    }
    try {
      await inbox.publish(
        PhoneState(revision: _syncRevision, library: libraryHash(_base)),
      );
    } catch (_) {
      // sem a pasta do app (armazenamento indisponível): o computador tenta depois
    }
  }

  /// Troca TODOS os dados do usuário pelos de [incoming] (resultado de uma
  /// sincronização: este aparelho passa a ter exatamente o que o outro tem).
  @override
  Future<void> importUserData(UserData incoming) async {
    await data.replaceAll(incoming);
    favorites = Set.of(incoming.favorites);
    playlists = List.of(incoming.playlists);
    stats = Map.of(incoming.stats);
    edits = Map.of(incoming.edits);
    _lyrics = Map.of(incoming.lyrics);
    _bubbles = Map.of(incoming.bubbles);
    _lyricsParsed.clear();
    _pruneCovers();
    _applyEdits();
    handler.updateTracks({for (final t in tracks) t.key: t});
    notifyListeners();
    await _dataChanged();
  }

  /// Apaga as capas personalizadas que nenhuma edição usa mais.
  void _pruneCovers() {
    final dir = coversDir;
    if (dir == null) return;
    final used = {
      for (final e in edits.values)
        if (e.coverPath != null) e.coverPath,
    };
    try {
      final folder = Directory(dir);
      if (!folder.existsSync()) return;
      for (final f in folder.listSync().whereType<File>()) {
        if (!used.contains(f.path)) f.deleteSync();
      }
    } catch (_) {}
  }

  /// Atende o que o computador deixou na pasta de sincronização, se houver.
  Future<void> importSync() async {
    final inbox = syncInbox;
    if (inbox == null || _importing) return;
    _importing = true;
    SyncIncoming? request;
    try {
      final dir = coversDir;
      request = await inbox.readIncoming(
        coverPath: dir == null ? null : (name) => pth.join(dir, name),
      );
      if (request == null) return;
      if (request.syncId == prefs.readSyncLastId()) {
        await inbox.clearIncoming(); // já aplicado (a remoção falhou antes)
        return;
      }
      final paths = [...request.scan, ...request.removed];
      if (paths.isNotEmpty) {
        try {
          await inbox.scanFiles(paths);
        } catch (_) {
          // o sistema indexa sozinho em seguida
        }
      }
      switch (request.kind) {
        case SyncKind.apply:
          final incoming = request.data;
          if (incoming != null) {
            if (dir != null) await inbox.takeCovers(dir);
            await importUserData(incoming);
          }
        case SyncKind.export:
          await inbox.writeExport(userData);
          await inbox.offerCovers([
            for (final e in edits.values)
              if (e.coverPath != null) e.coverPath!,
          ]);
      }
      await inbox.writeResult(
        SyncResult(
          syncId: request.syncId,
          status: SyncResult.applied,
          revision: _syncRevision,
        ),
      );
      await prefs.saveSyncLastId(request.syncId);
      await inbox.clearIncoming();
      if (request.kind == SyncKind.apply) {
        final added = request.added;
        notice(
          added == 0
              ? 'Sincronizado com o computador'
              : added == 1
              ? 'Sincronizado com o computador: 1 música nova'
              : 'Sincronizado com o computador: $added músicas novas',
        );
      }
      if (paths.isNotEmpty) await scan();
    } catch (e) {
      // Quem pediu fica sabendo; o pedido não é repetido em loop.
      final failed = request;
      if (failed != null) {
        try {
          await inbox.writeResult(
            SyncResult(
              syncId: failed.syncId,
              status: SyncResult.error,
              revision: _syncRevision,
              message: '$e',
            ),
          );
          await prefs.saveSyncLastId(failed.syncId);
          await inbox.clearIncoming();
        } catch (_) {}
      }
    } finally {
      _importing = false;
    }
  }

  // ------------------------------------------------------- edição de faixas

  Track? baseOf(String key) {
    for (final t in _base) {
      if (t.key == key) return t;
    }
    return null;
  }

  /// Salva a edição (campos nulos = valor original). Atualiza biblioteca e fila.
  Future<void> saveEdit(String key, TrackEdit edit) async {
    final oldCover = edits[key]?.coverPath;
    if (edit.isEmpty) {
      edits = Map.of(edits)..remove(key);
    } else {
      edits = {...edits, key: edit};
    }
    if (oldCover != null && oldCover != edit.coverPath) _deleteFile(oldCover);
    await data.saveEdit(key, edits[key]);
    await _dataChanged();
    _applyEdits();
    handler.updateTracks({for (final t in tracks) t.key: t});
    notifyListeners();
  }

  Future<void> resetEdit(String key) => saveEdit(key, const TrackEdit());

  /// Nome único para a capa de uma faixa (evita cache de imagem desatualizado).
  String newCoverFileName(String key) =>
      'cover_${key.hashCode.toUnsigned(32)}_${DateTime.now().millisecondsSinceEpoch}.jpg';

  void _deleteFile(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }

  void deleteDraftFile(String path) => _deleteFile(path);

  // ---------------------------------------------------------------- letras

  String? lyricsText(String key) => _lyrics[key];

  /// Letra interpretada da faixa (sincronizada se vier em LRC), ou null.
  Lyrics? lyricsOf(Track t) {
    final raw = _lyrics[t.key];
    if (raw == null || raw.trim().isEmpty) return null;
    return _lyricsParsed.putIfAbsent(t.key, () => parseLyrics(raw));
  }

  Future<void> setLyrics(String key, String text) async {
    _lyricsParsed.remove(key);
    if (text.trim().isEmpty) {
      _lyrics = Map.of(_lyrics)..remove(key);
    } else {
      _lyrics = {..._lyrics, key: text};
    }
    notifyListeners();
    await data.saveLyrics(key, _lyrics[key]);
    await _dataChanged();
  }

  /// Escolhe um .lrc/.txt no aparelho e guarda o texto como letra da faixa.
  /// Retorna false se cancelado ou vazio.
  Future<bool> importLyrics(String key) async {
    final text = await source.pickLyrics();
    if (text == null || text.trim().isEmpty) return false;
    await setLyrics(key, text);
    return true;
  }

  // ----------------------------------------------------------- Loop Bubble

  /// Bubbles que o usuário salvou nesta faixa, na ordem em que foram criadas.
  List<SavedBubble> bubblesOf(String key) => _bubbles[key] ?? const [];

  Future<void> saveBubbles(String key, List<SavedBubble> list) async {
    _bubbles = list.isEmpty
        ? (Map.of(_bubbles)..remove(key))
        : {..._bubbles, key: List.unmodifiable(list)};
    notifyListeners();
    await data.saveBubbles(key, list);
    await _dataChanged();
  }

  // ----------------------------------------------------------- segundo plano

  /// Continuar tocando depois de remover o app dos recentes.
  bool keepPlaying = true;

  Future<void> setKeepPlaying(bool v) async {
    keepPlaying = v;
    handler.keepPlayingWhenClosed = v;
    notifyListeners();
    await prefs.saveKeepPlaying(v);
  }

  // ------------------------------------------------- reprodução avançada

  double get speed => handler.speed;

  Future<void> setSpeed(double v) async {
    await handler.setSpeed(v);
    notifyListeners();
  }

  double get volume => handler.volume;

  /// Volume geral do desktop (0 a 1).
  Future<void> setVolume(double v) async {
    await handler.setVolume(v.clamp(0.0, 1.0));
    notifyListeners();
    await prefs.saveVolume(handler.volume);
  }

  Future<void> setGapless(bool v) async {
    gapless = v;
    handler.gapless = v;
    notifyListeners();
    await prefs.saveGapless(v);
  }

  Future<void> setCrossfade(int sec) async {
    crossfadeSec = sec.clamp(0, 12);
    handler.crossfade = Duration(seconds: crossfadeSec);
    notifyListeners();
    await prefs.saveCrossfade(crossfadeSec);
  }

  Future<void> setAudioFx(AudioFx next) async {
    fx = next;
    notifyListeners();
    await prefs.saveAudioFx(next);
    await handler.applyEffects(next);
  }

  Future<void> setCoverColors(bool v) async {
    coverColors = v;
    notifyListeners();
    await prefs.saveCoverColors(v);
  }

  Future<void> setVisualizer(bool v) async {
    visualizer = v;
    notifyListeners();
    await prefs.saveVisualizer(v);
  }

  // ------------------------------------------------------------ reprodução

  Future<void> playList(List<Track> list, int index) =>
      handler.playQueue(list, index);

  Future<void> playAll(List<Track> list, {bool shuffle = false}) async {
    if (list.isEmpty) return;
    await handler.setShuffleMode(
      shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
    await handler.playQueue(list, 0);
  }

  // ------------------------------------------------------- widget da tela inicial

  String? _widgetKey;

  void _watchWidget() {
    void push() {
      final item = handler.mediaItem.value;
      final playing = handler.playbackState.value.playing;
      final key = '${item?.id}|${item?.title}|${item?.artist}|$playing';
      if (key == _widgetKey) return;
      _widgetKey = key;
      unawaited(
        source.updateWidget(
          title: item?.title ?? '',
          artist: item?.artist ?? '',
          playing: playing,
        ),
      );
    }

    handler.mediaItem.listen((_) => push());
    handler.playbackState
        .map((s) => s.playing)
        .distinct()
        .listen((_) => push());
  }

  @override
  void dispose() {
    _disposed = true;
    downloads?.removeListener(_onDownloadChange);
    _changeTimer?.cancel();
    _notices.close();
    super.dispose();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'library_source.dart';
import 'music_scope.dart';

/// Extensões de áudio que o RESONANCE lista no desktop.
const desktopAudioExtensions = {
  'mp3',
  'flac',
  'm4a',
  'aac',
  'ogg',
  'oga',
  'opus',
  'wav',
  'wma',
  'aif',
  'aiff',
  'alac',
  'ape',
  'mka',
  'webm', //
};

const _coverNames = [
  'cover',
  'folder',
  'front',
  'album',
  'albumart',
  'artwork',
];
const _coverExts = ['jpg', 'jpeg', 'png', 'webp'];

/// Pasta Music do usuário em cada sistema. `RESONANCE_MUSIC_DIR` sobrepõe (útil para testes).
Directory resolveMusicDirectory({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final override = env['RESONANCE_MUSIC_DIR'];
  if (override != null && override.trim().isNotEmpty) {
    return Directory(override.trim());
  }
  if (Platform.isWindows) {
    final profile =
        env['USERPROFILE'] ??
        '${env['HOMEDRIVE'] ?? 'C:'}${env['HOMEPATH'] ?? r'\'}';
    return Directory(p.join(profile, 'Music'));
  }
  final home = env['HOME'] ?? '';
  if (Platform.isLinux) {
    // XDG: ~/.config/user-dirs.dirs pode apontar a pasta de música para outro lugar.
    try {
      final conf = File(
        p.join(
          env['XDG_CONFIG_HOME'] ?? p.join(home, '.config'),
          'user-dirs.dirs',
        ),
      );
      if (conf.existsSync()) {
        for (final line in conf.readAsLinesSync()) {
          final m = RegExp(r'^\s*XDG_MUSIC_DIR\s*=\s*"?([^"]+)"?\s*$')
              .firstMatch(line);
          if (m != null) {
            return Directory(m.group(1)!.replaceFirst(r'$HOME', home));
          }
        }
      }
    } catch (_) {}
  }
  return Directory(p.join(home, 'Music'));
}

/// Biblioteca do computador: varre a pasta Music (e subpastas) do usuário, lê as tags
/// dos arquivos e avisa quando algo muda. Nunca grava nada na pasta de músicas.
class DesktopLibrarySource implements LibrarySource {
  DesktopLibrarySource({Directory? musicDir, Directory? supportDir})
    : musicDir = musicDir ?? resolveMusicDirectory(),
      _supportOverride = supportDir {
    musicDisplayPath = this.musicDir.path;
  }

  final Directory musicDir;
  final Directory? _supportOverride;

  void Function(String event)? _handler;
  StreamSubscription<FileSystemEvent>? _watch;
  final Map<int, _TrackFile> _files = {};
  Directory? _support;

  Future<Directory> _supportDir() async {
    final d = _support ??=
        _supportOverride ?? await getApplicationSupportDirectory();
    await d.create(recursive: true);
    return d;
  }

  @override
  set eventHandler(void Function(String event)? handler) => _handler = handler;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  // ---------------------------------------------------------------- biblioteca

  @override
  Future<List<Map<dynamic, dynamic>>> queryMusic() async {
    if (!await musicDir.exists()) {
      await _stopWatching();
      return const [];
    }
    final support = await _supportDir();
    final cacheFile = File(p.join(support.path, 'library_cache.json'));
    var cache = <String, Map<String, Object?>>{};
    try {
      if (await cacheFile.exists()) {
        final raw = jsonDecode(await cacheFile.readAsString());
        if (raw is Map &&
            raw['v'] == _cacheVersion &&
            raw['root'] == musicDir.path) {
          cache = {
            for (final e in (raw['files'] as Map).entries)
              e.key as String: Map<String, Object?>.from(e.value as Map),
          };
        }
      }
    } catch (_) {
      cache = {}; // cache corrompido: reconstrói
    }

    final root = musicDir.path;
    final List<Map<String, Object?>> found;
    try {
      found = await Isolate.run(() => scanMusicDirectory(root, cache));
    } on FileSystemException catch (e) {
      throw LibraryException('Não foi possível ler $root: ${e.message}');
    }

    _files.clear();
    for (final m in found) {
      _files[m['id'] as int] = _TrackFile(
        m['path'] as String,
        m['mtime'] as int,
      );
    }
    try {
      await cacheFile.writeAsString(
        jsonEncode({
          'v': _cacheVersion,
          'root': root,
          'files': {for (final m in found) m['path'] as String: m},
        }),
      );
    } catch (_) {}
    _startWatching();
    return found;
  }

  static const _cacheVersion = 2;

  void _startWatching() {
    if (_watch != null) return;
    try {
      _watch = musicDir.watch(recursive: true).listen((e) {
        final ext = p.extension(e.path).replaceFirst('.', '').toLowerCase();
        if (ext.isEmpty || desktopAudioExtensions.contains(ext)) {
          _handler?.call('libraryChanged');
        }
      }, onError: (_) {});
    } catch (_) {
      // Sem observador neste sistema: a biblioteca atualiza ao abrir/voltar ao app.
    }
  }

  Future<void> _stopWatching() async {
    await _watch?.cancel();
    _watch = null;
  }

  Future<void> dispose() => _stopWatching();

  // -------------------------------------------------------------------- capas

  @override
  Future<String?> artworkPath(int trackId) async {
    final file = _files[trackId];
    if (file == null) return null;
    final dir = Directory(p.join((await _supportDir()).path, 'artwork'));
    final out = File(p.join(dir.path, '${trackId}_${file.mtime}.img'));
    final none = File('${out.path}.none');
    if (await out.exists()) return out.path;
    if (await none.exists()) return null;
    await dir.create(recursive: true);
    final Uint8List? bytes;
    final path = file.path;
    try {
      bytes = await Isolate.run(() => extractArtwork(path));
    } catch (_) {
      return null;
    }
    try {
      if (bytes == null || bytes.isEmpty) {
        await none.writeAsBytes(const []);
        return null;
      }
      await out.writeAsBytes(bytes);
      return out.path;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> pickCover(String fileName) async {
    try {
      final picked = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Imagens',
            extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
          ),
        ],
      );
      if (picked == null) return null;
      final dir = Directory(p.join((await _supportDir()).path, 'covers'));
      await dir.create(recursive: true);
      final out = File(p.join(dir.path, fileName));
      await out.writeAsBytes(await picked.readAsBytes());
      return out.path;
    } catch (_) {
      return null; // seletor indisponível ou arquivo ilegível: igual a cancelar
    }
  }

  @override
  Future<String?> pickLyrics() async {
    try {
      final picked = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Letras', extensions: ['lrc', 'txt']),
        ],
      );
      if (picked == null) return null;
      return utf8.decode(await picked.readAsBytes(), allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------- sistema

  @override
  Future<String> manufacturer() async => '';

  /// No desktop não há permissão para ajustar: abre a pasta de músicas no gerenciador de arquivos.
  @override
  Future<void> openAppSettings() async {
    try {
      final path = musicDir.path;
      if (Platform.isWindows) {
        await Process.run('explorer', [path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [path]);
      } else {
        await Process.run('xdg-open', [path]);
      }
    } catch (_) {}
  }

  @override
  Future<void> openBatterySettings() async {}

  @override
  Future<void> updateWidget({
    required String title,
    required String artist,
    required bool playing,
  }) async {}

  @override
  Future<String?> takeLaunchAction() async => null;
}

class _TrackFile {
  const _TrackFile(this.path, this.mtime);
  final String path;
  final int mtime;
}

// ---------------------------------------------------------------- varredura
// Funções de nível superior para rodar em outro isolate (sem travar a interface).

/// Id estável (53 bits) derivado do texto; não muda entre execuções.
int stableId(String text) {
  var h = 0xcbf29ce484222325 & 0x7fffffffffffffff;
  for (final c in utf8.encode(text)) {
    h ^= c;
    h = (h * 0x100000001b3) & 0x7fffffffffffffff;
  }
  return (h & 0x1fffffffffffff) | 1;
}

String _mimeFor(String ext) => switch (ext) {
  'mp3' => 'audio/mpeg',
  'flac' => 'audio/flac',
  'm4a' || 'alac' => 'audio/mp4',
  'aac' => 'audio/aac',
  'ogg' || 'oga' => 'audio/ogg',
  'opus' => 'audio/opus',
  'wav' => 'audio/wav',
  'wma' => 'audio/x-ms-wma',
  'aif' || 'aiff' => 'audio/aiff',
  _ => 'audio/$ext',
};

/// Lê a pasta [root] e devolve um mapa por arquivo de áudio, no formato que o
/// [LibraryRepository] espera. Reaproveita [cache] para arquivos que não mudaram.
List<Map<String, Object?>> scanMusicDirectory(
  String root,
  Map<String, Map<String, Object?>> cache,
) {
  final result = <Map<String, Object?>>[];
  final entries = Directory(root).listSync(recursive: true, followLinks: false);
  for (final entity in entries) {
    if (entity is! File) continue;
    final ext = p.extension(entity.path).replaceFirst('.', '').toLowerCase();
    if (!desktopAudioExtensions.contains(ext)) continue;
    final rel = p.relative(entity.path, from: root).replaceAll('\\', '/');
    if (rel.startsWith('..')) continue;
    final FileStat stat;
    try {
      stat = entity.statSync();
    } catch (_) {
      continue;
    }
    final mtime = stat.modified.millisecondsSinceEpoch;
    final cached = cache[entity.path];
    if (cached != null &&
        cached['mtime'] == mtime &&
        cached['size'] == stat.size) {
      result.add(cached);
      continue;
    }
    result.add(_readTrack(entity, rel, ext, stat, mtime));
  }
  return result;
}

Map<String, Object?> _readTrack(
  File file,
  String rel,
  String ext,
  FileStat stat,
  int mtime,
) {
  String? title, artist, album;
  int year = 0, track = 0, durationMs = 0;
  try {
    final md = readMetadata(file);
    title = md.title;
    artist = md.artist;
    album = md.album;
    year = md.year?.year ?? 0;
    track = md.trackNumber ?? 0;
    durationMs = md.duration?.inMilliseconds ?? 0;
  } catch (_) {
    // Tags ilegíveis: a faixa entra com o nome do arquivo.
  }
  final slash = rel.lastIndexOf('/');
  final folder = slash < 0 ? '' : '${rel.substring(0, slash)}/';
  final relativePath = 'Music/$folder';
  final created = stat.changed.isBefore(stat.modified)
      ? stat.changed
      : stat.modified;
  return {
    'id': stableId('$relativePath${p.basename(file.path)}'),
    'uri': Uri.file(file.path).toString(),
    'path': file.path,
    'displayName': p.basename(file.path),
    'title': title,
    'artist': artist,
    'album': album,
    'albumId': stableId('$relativePath${album ?? ''}'),
    'durationMs': durationMs,
    'track': track,
    'year': year,
    'dateAdded': created.millisecondsSinceEpoch ~/ 1000,
    'mimeType': _mimeFor(ext),
    'size': stat.size,
    'mtime': mtime,
    'relativePath': relativePath,
    'volume': primaryVolume,
  };
}

/// Capa embutida no arquivo ou, na falta dela, uma imagem de capa na mesma pasta.
Uint8List? extractArtwork(String path) {
  try {
    final pics = readMetadata(File(path), getImage: true).pictures;
    if (pics.isNotEmpty) {
      final front = pics.where((e) => e.pictureType == PictureType.coverFront);
      return (front.isNotEmpty ? front.first : pics.first).bytes;
    }
  } catch (_) {}
  try {
    final dir = Directory(p.dirname(path));
    for (final e in dir.listSync(followLinks: false)) {
      if (e is! File) continue;
      final name = p.basenameWithoutExtension(e.path).toLowerCase();
      final ext = p.extension(e.path).replaceFirst('.', '').toLowerCase();
      if (_coverNames.contains(name) && _coverExts.contains(ext)) {
        return e.readAsBytesSync();
      }
    }
  } catch (_) {}
  return null;
}

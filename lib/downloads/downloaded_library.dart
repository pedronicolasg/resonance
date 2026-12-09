/// Faixas baixadas: os próprios arquivos são o índice (sem banco, sem linhas órfãs).
library;

import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

import '../data/track.dart';

/// Caminho relativo das baixadas dentro da biblioteca (compõe o `Track.key`).
const downloadsRelativePath = 'Music/Downloads/';

String downloadKey(String fileName) => '$downloadsRelativePath$fileName';

/// Id negativo e estável, para nunca colidir com os ids do MediaStore.
int _idFor(String name) {
  var h = 0x811c9dc5;
  for (final c in name.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return -h - 1;
}

Future<List<Track>> scanDownloads(String dir, String coverDir) =>
    Isolate.run(() => _scan(dir, coverDir));

List<Track> _scan(String dir, String coverDir) {
  final folder = Directory(dir);
  if (!folder.existsSync()) return const [];
  Directory(coverDir).createSync(recursive: true);
  final out = <Track>[];
  for (final file in folder.listSync().whereType<File>()) {
    if (p.extension(file.path).toLowerCase() != '.mp3') continue;
    final name = p.basename(file.path);
    try {
      final id = _idFor(name);
      final cover = File(p.join(coverDir, '${-id}.jpg'));
      final stat = file.statSync();
      // Baixar de novo troca o arquivo: a capa em cache é refeita.
      final needsCover =
          !cover.existsSync() ||
          cover.lastModifiedSync().isBefore(stat.modified);
      final md = readMetadata(file, getImage: needsCover);
      if (needsCover && md.pictures.isNotEmpty) {
        cover.writeAsBytesSync(md.pictures.first.bytes);
      }
      final title = md.title?.trim() ?? '';
      final artist = md.artist?.trim() ?? '';
      out.add(
        Track(
          id: id,
          uri: file.uri.toString(),
          displayName: name,
          title: title.isEmpty ? p.basenameWithoutExtension(name) : title,
          artist: artist.isEmpty ? unknownArtist : artist,
          album: 'Downloads',
          duration: md.duration ?? Duration.zero,
          relativePath: downloadsRelativePath,
          mimeType: 'audio/mpeg',
          size: stat.size,
          dateAdded: stat.modified.millisecondsSinceEpoch ~/ 1000,
          coverPath: cover.existsSync() ? cover.path : null,
        ),
      );
    } catch (_) {
      // arquivo ilegível não entra na biblioteca
    }
  }
  return out;
}

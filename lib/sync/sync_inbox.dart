/// Lado do celular da sincronização por USB: publica o estado e lê o que o computador
/// deixou na pasta própria do app (`Android/data/<pacote>/files/sync`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/user_data.dart';
import 'sync_protocol.dart';

class SyncInbox {
  SyncInbox(this.dir, {required this.scanFiles});

  /// Pasta da troca (`.../files/sync`).
  final String dir;

  /// Pede ao sistema que indexe já os arquivos (relativos ao armazenamento
  /// interno, sempre dentro de `Music/`). Para arquivos apagados, faz o sistema
  /// esquecê-los.
  final Future<void> Function(List<String> relativePaths) scanFiles;

  File _file(String name) => File(p.join(dir, name));

  /// Capas personalizadas em trânsito (o computador as deixa aqui ou vem buscá-las).
  Directory get covers => Directory(p.join(dir, coversFolder));

  Future<void> _write(String name, Object json) async {
    await Directory(dir).create(recursive: true);
    final tmp = _file('$name.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(_file(name).path);
  }

  Future<void> publish(PhoneState state) => _write(phoneStateFile, state);

  /// Pedido pendente do computador, se houver. Um arquivo ilegível é descartado.
  /// [coverPath] diz onde as capas personalizadas do pedido ficam neste aparelho.
  Future<SyncIncoming?> readIncoming({
    String? Function(String file)? coverPath,
  }) async {
    final file = _file(incomingFile);
    if (!await file.exists()) return null;
    try {
      final raw = jsonDecode(await file.readAsString());
      return SyncIncoming.fromJson(
        (raw as Map).cast<String, dynamic>(),
        coverPath: coverPath,
      );
    } catch (_) {
      await clearIncoming();
      return null;
    }
  }

  Future<void> clearIncoming() async {
    try {
      await _file(incomingFile).delete();
    } on FileSystemException {
      // já não existe
    }
  }

  Future<void> writeResult(SyncResult result) => _write(resultFile, result);

  /// Grava os dados para o computador trazer (`export`).
  Future<void> writeExport(UserData data) =>
      _write(exportFile, userDataToJson(data));

  /// Copia as capas deixadas pelo computador para [target] e esvazia a pasta de trânsito.
  Future<void> takeCovers(String target) async {
    final src = covers;
    if (!await src.exists()) return;
    await Directory(target).create(recursive: true);
    for (final f in await src.list().toList()) {
      if (f is! File) continue;
      await f.copy(p.join(target, p.basename(f.path)));
      await f.delete();
    }
  }

  /// Põe cópias das capas [paths] na pasta de trânsito para o computador buscar.
  Future<void> offerCovers(Iterable<String> paths) async {
    final dst = covers;
    if (await dst.exists()) await dst.delete(recursive: true);
    await dst.create(recursive: true);
    for (final path in paths) {
      final f = File(path);
      if (await f.exists()) await f.copy(p.join(dst.path, p.basename(path)));
    }
  }
}

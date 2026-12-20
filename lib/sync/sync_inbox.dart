/// Lado do celular da sincronização por USB: publica o estado das playlists e lê o
/// que o computador deixou na pasta própria do app (`Android/data/<pacote>/files/sync`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'sync_protocol.dart';

class SyncInbox {
  SyncInbox(this.dir, {required this.scanFiles});

  /// Pasta da troca (`.../files/sync`).
  final String dir;

  /// Pede ao sistema que indexe já os arquivos recém-chegados (relativos ao
  /// armazenamento interno, sempre dentro de `Music/`).
  final Future<void> Function(List<String> relativePaths) scanFiles;

  File _file(String name) => File(p.join(dir, name));

  Future<void> _write(String name, Object json) async {
    await Directory(dir).create(recursive: true);
    final tmp = _file('$name.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(_file(name).path);
  }

  Future<void> publish(PhoneState state) => _write(phoneStateFile, state);

  /// Pedido pendente do computador, se houver. Um arquivo ilegível é descartado.
  Future<SyncIncoming?> readIncoming() async {
    final file = _file(incomingFile);
    if (!await file.exists()) return null;
    try {
      final raw = jsonDecode(await file.readAsString());
      return SyncIncoming.fromJson((raw as Map).cast<String, dynamic>());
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
}

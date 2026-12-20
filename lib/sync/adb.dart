/// Acesso ao celular pela depuração USB, via o executável `adb`.
library;

import 'dart:convert';
import 'dart:io';

class AdbException implements Exception {
  const AdbException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AdbDevice {
  const AdbDevice(this.serial, this.state, {this.model = ''});
  final String serial;

  /// `device` (pronto), `unauthorized` (falta aceitar no celular), `offline`...
  final String state;
  final String model;

  bool get ready => state == 'device';

  String get label => model.isEmpty ? serial : model.replaceAll('_', ' ');
}

/// O mínimo de adb que a sincronização usa (permite testar sem celular).
abstract class Adb {
  Future<List<AdbDevice>> devices();

  /// Executa [command] no shell do aparelho e devolve a saída (UTF-8).
  Future<String> shell(String serial, String command);

  Future<void> push(String serial, String local, String remote);
  Future<void> pull(String serial, String remote, String local);
}

/// Aspas para o shell do Android (`sh`): tudo literal, inclusive acentos e espaços.
String shQuote(String s) => "'${s.replaceAll("'", "'\\''")}'";

/// Interpreta a saída de `adb devices -l`.
List<AdbDevice> parseDevices(String out) {
  final list = <AdbDevice>[];
  for (final line in const LineSplitter().convert(out)) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('List of devices') || t.startsWith('*')) {
      continue;
    }
    final parts = t.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    var model = '';
    for (final part in parts.skip(2)) {
      if (part.startsWith('model:')) model = part.substring(6);
    }
    list.add(AdbDevice(parts[0], parts[1], model: model));
  }
  return list;
}

class ProcessAdb implements Adb {
  ProcessAdb(this.executable);
  final String executable;

  Future<ProcessResult> _run(List<String> args, {Duration? timeout}) async {
    final Future<ProcessResult> run = Process.run(
      executable,
      args,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    try {
      return timeout == null ? await run : await run.timeout(timeout);
    } on ProcessException catch (e) {
      throw AdbException('Não foi possível executar o adb: ${e.message}');
    }
  }

  void _check(ProcessResult r, String what) {
    if (r.exitCode == 0) return;
    final msg = '${r.stderr}'.trim().isNotEmpty ? r.stderr : r.stdout;
    throw AdbException('$what: ${'$msg'.trim()}');
  }

  @override
  Future<List<AdbDevice>> devices() async {
    final r = await _run([
      'devices',
      '-l',
    ], timeout: const Duration(seconds: 30));
    _check(r, 'adb devices');
    return parseDevices('${r.stdout}');
  }

  @override
  Future<String> shell(String serial, String command) async {
    final r = await _run(['-s', serial, 'shell', command]);
    _check(r, 'adb shell');
    return '${r.stdout}';
  }

  @override
  Future<void> push(String serial, String local, String remote) async {
    final r = await _run(['-s', serial, 'push', local, remote]);
    _check(r, 'Falha ao enviar ${remote.split('/').last}');
  }

  @override
  Future<void> pull(String serial, String remote, String local) async {
    final r = await _run(['-s', serial, 'pull', remote, local]);
    _check(r, 'Falha ao trazer ${remote.split('/').last}');
  }
}

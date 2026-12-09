import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'audio_extractor.dart';
import 'desktop_tools.dart';

/// Argumentos do yt-dlp: os mesmos do Android, mais o que o computador exige.
List<String> ytDlpArguments(String url, String outputDir, ToolPaths tools) => [
  '--ignore-config', // a configuração pessoal do yt-dlp não muda o resultado
  '--newline',
  '--no-playlist',
  '--no-update',
  '--ffmpeg-location', tools.ffmpegDir,
  '--js-runtimes', 'deno:${tools.deno}',
  '-P', outputDir,
  '-o', '%(title).100B [%(id)s].%(ext)s',
  '-f', 'bestaudio[audio_channels<=?2]/bestaudio',
  '-x', '--audio-format', 'mp3', '--audio-quality', '192K',
  '--embed-metadata', '--embed-thumbnail', '--convert-thumbnails', 'jpg',
  '--postprocessor-args', coverPostprocessorArgs,
  '--parse-metadata', '%(channel)s:%(meta_artist)s',
  '--', url,
];

/// Argumentos para listar os vídeos de uma playlist.
List<String> ytDlpListArguments(String url) => [
  '--ignore-config',
  '--no-update',
  '--yes-playlist',
  '--flat-playlist',
  '--print',
  listPrintTemplate,
  '--',
  url,
];

/// yt-dlp como processo, no Windows, Linux e macOS.
class DesktopExtractor extends AudioExtractor {
  DesktopExtractor(this.tools);
  final DesktopTools tools;

  Process? _process;
  String? _id;
  final Set<String> _cancelled = {};

  @override
  Future<String?> download({
    required String url,
    required String outputDir,
    required String processId,
    required void Function(double percent) onProgress,
  }) {
    final progress = RegExp(r'^\[download\]\s+([\d.]+)%');
    return _run(processId, (tools) => ytDlpArguments(url, outputDir, tools), (
      line,
    ) {
      final match = progress.firstMatch(line);
      if (match != null) onProgress(double.parse(match.group(1)!));
      if (line.startsWith('[ExtractAudio]')) onProgress(100);
    });
  }

  @override
  Future<Listing> list({
    required String url,
    required String outputDir,
    required String processId,
  }) async {
    final ids = <String>[];
    final error = await _run(processId, (_) => ytDlpListArguments(url), (line) {
      final id = listedId(line);
      if (id != null) ids.add(id);
    });
    return (ids: ids, error: error);
  }

  Future<String?> _run(
    String processId,
    List<String> Function(ToolPaths) arguments,
    void Function(String line) onLine,
  ) async {
    _id = processId;
    bool cancelled() => _cancelled.contains(processId);
    try {
      final paths = await tools.ensure(
        onNote: (n) => onNote?.call(n),
        cancelled: cancelled,
      );
      if (cancelled()) return 'cancelado';
      onNote?.call(null);

      final process = await Process.start(
        paths.ytDlp,
        arguments(paths),
        environment: {'PYTHONIOENCODING': 'utf-8'},
      );
      _process = process;
      if (cancelled()) await _killTree(process.pid);

      final errors = StringBuffer();
      const utf = Utf8Decoder(allowMalformed: true);
      final out = process.stdout
          .transform(utf)
          .transform(const LineSplitter())
          .forEach(onLine);
      final err = process.stderr
          .transform(utf)
          .transform(const LineSplitter())
          .forEach(errors.writeln);
      final code = await process.exitCode;
      await Future.wait([out, err]);
      if (code == 0) return null;
      return errors.isEmpty
          ? 'yt-dlp terminou com o código $code'
          : errors.toString();
    } on ToolException catch (e) {
      return 'SETUP: ${e.message}';
    } on ProcessException catch (e) {
      return 'SETUP: Não foi possível executar ${e.executable}: ${e.message}';
    } finally {
      _process = null;
      _cancelled.remove(processId);
    }
  }

  @override
  Future<void> cancel(String processId) async {
    if (processId != _id) return;
    _cancelled.add(processId);
    final process = _process;
    if (process != null) await _killTree(process.pid);
  }

  /// O yt-dlp cria filhos (FFmpeg, Deno): é preciso encerrar a árvore toda.
  Future<void> _killTree(int pid) async {
    if (Platform.isWindows) {
      await Process.run('taskkill', ['/T', '/F', '/PID', '$pid']);
      return;
    }
    final table =
        '${(await Process.run('ps', ['-A', '-o', 'pid=,ppid='])).stdout}';
    final pairs = [
      for (final line in table.split('\n'))
        if (line.trim().isNotEmpty)
          line.trim().split(RegExp(r'\s+')).map(int.parse).toList(),
    ];
    final tree = [pid];
    for (var i = 0; i < tree.length; i++) {
      tree.addAll([
        for (final pair in pairs)
          if (pair[1] == tree[i]) pair[0],
      ]);
    }
    for (final child in tree) {
      Process.killPid(child, ProcessSignal.sigkill);
    }
  }

  /// A instalada é do gerenciador de pacotes: não é tocada. Baixa uma cópia nova
  /// para o app, que passa a valer por ser mais recente.
  @override
  Future<bool> update() async {
    try {
      await tools.fetch(
        'yt-dlp',
        onNote: (n) => onNote?.call(n),
        cancelled: () => false,
      );
      return true;
    } on Exception {
      return false;
    }
  }
}

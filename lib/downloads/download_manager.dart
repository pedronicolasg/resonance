import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'audio_extractor.dart';
import 'download_errors.dart';
import 'downloaded_library.dart';

enum DownloadStatus { idle, preparing, downloading, converting, updating, done, failed }

/// Notificação do serviço em primeiro plano (DownloadService.kt), que mantém o processo vivo.
abstract class DownloadNotifier {
  Future<void> show(String text, int percent);
  Future<void> hide();

  /// Encerra o FFmpeg que sobra quando o yt-dlp (o processo pai) é cancelado.
  Future<void> killChildren(String workPath);
}

/// Computador: sem serviço nem notificação (o app continua na bandeja).
class NoDownloadNotifier implements DownloadNotifier {
  @override
  Future<void> show(String text, int percent) async {}
  @override
  Future<void> hide() async {}
  @override
  Future<void> killChildren(String workPath) async {}
}

class ServiceDownloadNotifier implements DownloadNotifier {
  static const _channel = MethodChannel('br.resonance/downloads');

  @override
  Future<void> show(String text, int percent) => _call('show', {'text': text, 'percent': percent});

  @override
  Future<void> hide() => _call('hide');

  @override
  Future<void> killChildren(String workPath) => _call('killChildren', {'path': workPath});

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod(method, args);
    } on PlatformException {
      // a notificação é opcional; o download continua
    } on MissingPluginException {
      // testes
    }
  }
}

/// Um download por vez. Tudo é feito numa pasta temporária; só o MP3 pronto é movido
/// para [dir], então cancelar ou falhar não deixa nada na biblioteca.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required this.extractor,
    required this.dir,
    this.coverDir,
    String? stagingDir,
    DownloadNotifier? notifier,
  })  : notifier = notifier ?? ServiceDownloadNotifier(),
        _staging = Directory(stagingDir ?? '$dir.partial') {
    _delete(_staging); // sobras de um app encerrado no meio de um download
    extractor.onNote = (value) {
      note = value;
      if (busy) _set(status);
    };
  }

  final AudioExtractor extractor;
  final String dir;
  /// Pasta das capas das baixadas que ficam fora da biblioteca do sistema (Android).
  /// Null no computador: [dir] fica dentro de Music e a varredura normal já as acha.
  final String? coverDir;

  String? note;
  final DownloadNotifier notifier;

  /// Chamado quando um MP3 novo está em [dir].
  Future<void> Function(String trackKey, String? playlistId)? onDownloaded;

  DownloadStatus status = DownloadStatus.idle;
  double percent = 0;
  String? error;
  String? url;
  String? _playlistId;
  String? _processId;
  bool _cancelled = false;
  int _shown = -1;

  /// Fora de [dir] (e, no computador, fora de Music, para a varredura não ver parciais).
  final Directory _staging;

  bool get busy => const {
        DownloadStatus.preparing,
        DownloadStatus.downloading,
        DownloadStatus.converting,
        DownloadStatus.updating,
      }.contains(status);

  bool get cancelling => _cancelled && busy;

  Future<void> start(String input, {String? playlistId}) async {
    if (busy) return;
    final clean = youtubeUrl(input);
    if (clean == null) {
      url = null;
      error = 'Cole um link do YouTube.';
      _set(DownloadStatus.failed);
      return;
    }
    url = clean;
    _playlistId = playlistId;
    _cancelled = false;
    error = null;
    percent = 0;
    _set(DownloadStatus.preparing);

    final work = Directory(p.join(_staging.path, '${DateTime.now().microsecondsSinceEpoch}'));
    try {
      await work.create(recursive: true);
      var failure = await _attempt(clean, work);
      // SABR/403: o yt-dlp embutido envelheceu. Atualiza e tenta uma vez mais.
      if (failure != null && !_cancelled && isExtractionError(failure)) {
        _set(DownloadStatus.updating);
        if (await extractor.update() && !_cancelled) {
          _delete(work);
          await work.create(recursive: true);
          failure = await _attempt(clean, work);
        }
      }
      if (_cancelled) return;
      if (failure != null) {
        _fail(failure);
        return;
      }
      final mp3 = work.listSync().whereType<File>().where((f) => f.path.endsWith('.mp3')).firstOrNull;
      if (mp3 == null) {
        _fail('nenhum MP3 gerado');
        return;
      }
      await Directory(dir).create(recursive: true);
      final name = p.basename(mp3.path);
      await _move(mp3, p.join(dir, name));
      await onDownloaded?.call(downloadKey(name), _playlistId);
      _set(DownloadStatus.done);
    } catch (e) {
      if (!_cancelled) _fail('$e');
    } finally {
      // Antes de apagar a pasta: um FFmpeg órfão continuaria convertendo.
      if (_cancelled) await notifier.killChildren(_staging.path);
      _delete(work);
      _processId = null;
      if (_cancelled) _set(DownloadStatus.idle);
      await notifier.hide();
    }
  }

  void _fail(String raw) {
    debugPrint('RESONANCE download: $raw');
    error = friendlyDownloadError(raw);
    _set(DownloadStatus.failed);
  }

  Future<String?> _attempt(String link, Directory work) {
    if (_cancelled) return Future.value('cancelado');
    final id = 'dl${DateTime.now().microsecondsSinceEpoch}';
    _processId = id;
    note = null;
    percent = 0;
    _shown = -1;
    _set(DownloadStatus.preparing);
    return extractor.download(
      url: link,
      outputDir: work.path,
      processId: id,
      onProgress: (value) {
        if (_cancelled) {
          extractor.cancel(id); // o cancelamento chegou antes de o processo existir
          return;
        }
        final next = value.clamp(0, 100).toDouble();
        if (next.floor() == _shown) return;
        _shown = next.floor();
        percent = next;
        if (next > 0) _set(next >= 100 ? DownloadStatus.converting : DownloadStatus.downloading);
      },
    );
  }

  Future<void> cancel() async {
    if (!busy) return;
    _cancelled = true;
    notifyListeners();
    final id = _processId;
    if (id != null) await extractor.cancel(id);
  }

  Future<void> retry() async {
    final link = url;
    if (link != null) await start(link, playlistId: _playlistId);
  }

  Future<void> _move(File file, String target) async {
    try {
      await file.rename(target);
    } on FileSystemException {
      // Outro disco: copia com nome provisório e só então renomeia.
      final partial = await file.copy('$target.part');
      await partial.rename(target);
    }
  }

  String get statusText => note != null && busy ? note! : switch (status) {
        DownloadStatus.idle => '',
        DownloadStatus.preparing => 'Preparando…',
        DownloadStatus.downloading => 'Baixando ${percent.floor()}%',
        DownloadStatus.converting => 'Convertendo para MP3…',
        DownloadStatus.updating => 'Atualizando o yt-dlp…',
        DownloadStatus.done => 'Download concluído. A música está na biblioteca.',
        DownloadStatus.failed => error ?? 'Falha no download.',
      };

  void _set(DownloadStatus next) {
    status = next;
    notifyListeners();
    if (busy) notifier.show(statusText, next == DownloadStatus.downloading ? percent.floor() : -1);
  }

  void _delete(Directory d) {
    try {
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }
}

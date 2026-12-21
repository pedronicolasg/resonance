import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'audio_extractor.dart';
import 'download_errors.dart';
import 'downloaded_library.dart';

enum DownloadStatus {
  idle,
  listing,
  preparing,
  downloading,
  converting,
  updating,
  done,
  failed,
}

/// Notificação do serviço em primeiro plano (DownloadService.kt), que mantém o processo vivo.
abstract class DownloadNotifier {
  Future<void> show(String text, int percent);
  Future<void> hide();

  /// Encerra o FFmpeg que sobra quando o yt-dlp (o processo pai) é cancelado.
  Future<void> killChildren(String workPath);

  /// Avisa o resultado (concluído ou falhou) a quem não está olhando o app.
  Future<void> finish(String text);
}

/// Computador: sem serviço nem notificação (o app continua na bandeja).
class NoDownloadNotifier implements DownloadNotifier {
  @override
  Future<void> show(String text, int percent) async {}
  @override
  Future<void> hide() async {}
  @override
  Future<void> killChildren(String workPath) async {}
  @override
  Future<void> finish(String text) async {}
}

class ServiceDownloadNotifier implements DownloadNotifier {
  static const _channel = MethodChannel('br.resonance/downloads');

  @override
  Future<void> show(String text, int percent) =>
      _call('show', {'text': text, 'percent': percent});

  @override
  Future<void> hide() => _call('hide');

  @override
  Future<void> killChildren(String workPath) =>
      _call('killChildren', {'path': workPath});

  @override
  Future<void> finish(String text) => _call('done', {'text': text});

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

/// Um download por vez (playlists vão faixa a faixa). Tudo é feito numa pasta temporária; só o MP3 pronto é movido
/// para [dir], então cancelar ou falhar não deixa nada na biblioteca.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required this.extractor,
    required this.dir,
    this.coverDir,
    String? stagingDir,
    DownloadNotifier? notifier,
  }) : notifier = notifier ?? ServiceDownloadNotifier(),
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
  bool _wholePlaylist = false;
  bool _updated = false;

  /// Faixa atual e total de uma playlist (0 = download avulso).
  int item = 0;
  int total = 0;
  int failures = 0;

  /// Fora de [dir] (e, no computador, fora de Music, para a varredura não ver parciais).
  final Directory _staging;

  bool get busy => const {
    DownloadStatus.listing,
    DownloadStatus.preparing,
    DownloadStatus.downloading,
    DownloadStatus.converting,
    DownloadStatus.updating,
  }.contains(status);

  bool get cancelling => _cancelled && busy;

  /// Andamento geral de 0 a 1 (uma playlist conta todas as faixas); null quando
  /// ainda não dá para medir.
  double? get progress {
    final within = switch (status) {
      DownloadStatus.downloading => percent / 100,
      DownloadStatus.converting => 1.0,
      _ => null,
    };
    if (within == null) {
      return total > 0 && item > 1 ? (item - 1) / total : null;
    }
    return total > 0 ? ((item - 1) + within) / total : within;
  }

  /// [wholePlaylist] só importa quando o link é de um vídeo dentro de uma playlist.
  Future<void> start(
    String input, {
    String? playlistId,
    bool wholePlaylist = false,
  }) async {
    if (busy) return;
    final clean = youtubeUrl(input);
    if (clean == null) {
      url = null;
      error = 'Cole um link do YouTube.';
      _set(DownloadStatus.failed);
      return;
    }
    final kind = playlistLink(clean);
    final all =
        kind == PlaylistLink.only ||
        (kind == PlaylistLink.optional && wholePlaylist);
    url = clean;
    _playlistId = playlistId;
    _wholePlaylist = all;
    _cancelled = false;
    _updated = false;
    error = null;
    percent = 0;
    item = total = failures = 0;
    _set(all ? DownloadStatus.listing : DownloadStatus.preparing);

    final work = Directory(
      p.join(_staging.path, '${DateTime.now().microsecondsSinceEpoch}'),
    );
    try {
      if (all) {
        await _playlist(clean, work);
      } else {
        final failure = await _one(clean, work);
        if (_cancelled) return;
        failure == null ? _set(DownloadStatus.done) : _fail(failure);
      }
    } catch (e) {
      if (!_cancelled) _fail('$e');
    } finally {
      // Antes de apagar a pasta: um FFmpeg órfão continuaria convertendo.
      if (_cancelled) await notifier.killChildren(_staging.path);
      _delete(work);
      _processId = null;
      if (_cancelled) _set(DownloadStatus.idle);
      await notifier.hide();
      if (!_cancelled &&
          (status == DownloadStatus.done || status == DownloadStatus.failed)) {
        await notifier.finish(statusText);
      }
    }
  }

  /// Baixa um vídeo e o põe na biblioteca. Devolve null ou o texto do erro.
  Future<String?> _one(String link, Directory work) async {
    _delete(work);
    await work.create(recursive: true);
    final failure = await _withUpdate(() async {
      _delete(work);
      await work.create(recursive: true);
      return _attempt(link, work);
    });
    if (_cancelled || failure != null) return failure;
    final mp3 = work
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.mp3'))
        .firstOrNull;
    if (mp3 == null) return 'nenhum MP3 gerado';
    await Directory(dir).create(recursive: true);
    final name = p.basename(mp3.path);
    await _move(mp3, p.join(dir, name));
    await onDownloaded?.call(downloadKey(name), _playlistId);
    return null;
  }

  /// SABR/403: o yt-dlp embutido envelheceu. Atualiza (uma vez por download) e repete.
  Future<String?> _withUpdate(Future<String?> Function() run) async {
    var failure = await run();
    if (failure != null &&
        !_cancelled &&
        !_updated &&
        isExtractionError(failure)) {
      _updated = true;
      _set(DownloadStatus.updating);
      if (await extractor.update() && !_cancelled) failure = await run();
    }
    return failure;
  }

  Future<void> _playlist(String link, Directory work) async {
    await work.create(recursive: true);
    var ids = <String>[];
    final listError = await _withUpdate(() async {
      if (_cancelled) return 'cancelado';
      final id = _processId = 'ls${DateTime.now().microsecondsSinceEpoch}';
      _set(DownloadStatus.listing);
      final listing = await extractor.list(
        url: link,
        outputDir: work.path,
        processId: id,
      );
      ids = listing.ids.toSet().toList();
      return listing.error;
    });
    if (_cancelled) return;
    // Com vídeos listados, um erro parcial não impede de baixar o que veio.
    if (ids.isEmpty) {
      _fail(listError ?? 'playlist vazia');
      return;
    }

    total = ids.length;
    String? last;
    for (final id in ids) {
      if (_cancelled) return;
      item++;
      percent = 0;
      // Já baixada (ex.: "Tentar de novo"): só garante que está na playlist.
      final existing = _downloaded(id);
      if (existing != null) {
        await onDownloaded?.call(downloadKey(existing), _playlistId);
        continue;
      }
      final failure = await _one('https://www.youtube.com/watch?v=$id', work);
      if (_cancelled) return;
      if (failure == null) continue;
      debugPrint('RESONANCE download $id: $failure');
      failures++;
      last = failure;
      // Sem internet ou sem espaço, as próximas falhariam do mesmo jeito.
      // O mesmo se as três primeiras são recusadas (o yt-dlp não pôde ser atualizado).
      final refused = failures == 3 && item == 3 && isExtractionError(failure);
      if (isFatalError(failure) || refused) {
        _fail(failure);
        return;
      }
    }
    if (failures == total) {
      _fail(last!);
    } else {
      _set(DownloadStatus.done);
    }
  }

  String? _downloaded(String id) {
    final folder = Directory(dir);
    if (!folder.existsSync()) return null;
    return folder
        .listSync()
        .whereType<File>()
        .map((f) => p.basename(f.path))
        .where((name) => name.endsWith('[$id].mp3'))
        .firstOrNull;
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
          extractor.cancel(
            id,
          ); // o cancelamento chegou antes de o processo existir
          return;
        }
        final next = value.clamp(0, 100).toDouble();
        if (next.floor() == _shown) return;
        _shown = next.floor();
        percent = next;
        if (next > 0) {
          _set(
            next >= 100
                ? DownloadStatus.converting
                : DownloadStatus.downloading,
          );
        }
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
    if (link != null) {
      await start(link, playlistId: _playlistId, wholePlaylist: _wholePlaylist);
    }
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

  String get statusText {
    if (note != null && busy) return note!;
    final text = _statusText;
    return busy && total > 0 ? '$item de $total · $text' : text;
  }

  String get _summary {
    if (total == 0) return 'Download concluído. A música está na biblioteca.';
    final ok = total - failures;
    return failures == 0
        ? 'Playlist concluída: $ok de $total músicas na biblioteca.'
        : 'Playlist concluída: $ok de $total músicas na biblioteca; $failures não puderam ser baixadas.';
  }

  String get _statusText => switch (status) {
    DownloadStatus.idle => '',
    DownloadStatus.listing => 'Lendo a playlist…',
    DownloadStatus.preparing => 'Preparando…',
    DownloadStatus.downloading => 'Baixando ${percent.floor()}%',
    DownloadStatus.converting => 'Convertendo para MP3…',
    DownloadStatus.updating => 'Atualizando o yt-dlp…',
    DownloadStatus.done => _summary,
    DownloadStatus.failed => error ?? 'Falha no download.',
  };

  void _set(DownloadStatus next) {
    status = next;
    notifyListeners();
    if (busy) {
      notifier.show(
        statusText,
        next == DownloadStatus.downloading ? percent.floor() : -1,
      );
    }
  }

  void _delete(Directory d) {
    try {
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }
}

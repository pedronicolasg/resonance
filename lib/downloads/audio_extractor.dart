/// Fronteira com o yt-dlp. A implementação real é [YtDlpExtractor]; os testes usam um falso.
library;

import 'package:extractor/extractor.dart';
import 'package:flutter/foundation.dart';

/// Capa: o quadrado central da miniatura (no máximo 720x720) com JPEG de alta qualidade.
/// Sem isto o FFmpeg usa a qualidade padrão, bem baixa, e a capa fica 16:9.
const coverPostprocessorArgs =
    'ThumbnailsConvertor+ffmpeg_o:-q:v 2 -vf '
    '"crop=\'min(iw,ih)\':\'min(iw,ih)\'"';

/// Prefixo das linhas com os vídeos de uma playlist.
const _idPrefix = 'RESONANCE-ID:';
const listPrintTemplate = '$_idPrefix%(id)s';

/// O id do vídeo, se [line] for uma linha de [listPrintTemplate].
String? listedId(String line) {
  final text = line.trim();
  return text.startsWith(_idPrefix) ? text.substring(_idPrefix.length) : null;
}

/// Vídeos de uma playlist; [error] é o texto do yt-dlp quando a leitura falha.
typedef Listing = ({List<String> ids, String? error});

abstract class AudioExtractor {
  /// Aviso de preparação (ex.: "Baixando ffmpeg…"); null limpa.
  void Function(String? note)? onNote;

  /// Baixa só o áudio de [url] para [outputDir] como MP3 etiquetado.
  /// Devolve null se deu certo ou o texto de erro do yt-dlp.
  Future<String?> download({
    required String url,
    required String outputDir,
    required String processId,
    required void Function(double percent) onProgress,
  });

  /// Lista os vídeos da playlist de [url], sem baixar nada.
  Future<Listing> list({
    required String url,
    required String outputDir,
    required String processId,
  });

  Future<void> cancel(String processId);

  /// Atualiza o yt-dlp em tempo de execução. Devolve true se conseguiu.
  Future<bool> update();
}

class YtDlpExtractor extends AudioExtractor {
  final _yt = YoutubeDLFlutter.instance;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    final r = await _yt
        .initialize(); // inclui o FFmpeg embutido do youtubedl-android
    if (!r.success) {
      throw StateError(r.errorMessage ?? 'Falha ao iniciar o yt-dlp');
    }
    _ready = true;
  }

  @override
  Future<String?> download({
    required String url,
    required String outputDir,
    required String processId,
    required void Function(double percent) onProgress,
  }) async {
    await _init();
    final sub = _yt.onProgress
        .where((p) => p.processId == processId)
        .listen((p) => onProgress(p.progress));
    try {
      final r = await _yt.download(
        DownloadRequest(
          url: url,
          outputPath: outputDir,
          outputTemplate: '%(title).100B [%(id)s].%(ext)s',
          // Só faixas de áudio (nunca baixa vídeo para depois descartar); prefere estéreo.
          format: 'bestaudio[audio_channels<=?2]/bestaudio',
          extractAudio: true,
          audioFormat: 'mp3',
          embedMetadata: true, // ID3 (título)
          embedThumbnail: true, // capa embutida a partir da miniatura
          processId: processId,
          customOptions: {
            // O campo audioQuality do plugin só aceita 0–9; 192k CBR vai por aqui.
            '--audio-quality': '192K',
            '--convert-thumbnails': 'jpg',
            '--postprocessor-args': coverPostprocessorArgs,
            '--parse-metadata':
                '%(channel)s:%(meta_artist)s', // artista = canal
          },
        ),
      );
      return r.status == OperationStatus.success
          ? null
          : (r.errorMessage ?? 'Falha no download');
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<Listing> list({
    required String url,
    required String outputDir,
    required String processId,
  }) async {
    await _init();
    final ids = <String>[];
    // O plugin só devolve a saída do yt-dlp linha a linha, pelo log.
    final sub = _yt.onLog.where((l) => l.processId == processId).listen((l) {
      final id = listedId(l.message);
      if (id != null) ids.add(id);
    });
    try {
      final r = await _yt.download(
        DownloadRequest(
          url: url,
          outputPath: outputDir,
          noPlaylist: false,
          processId: processId,
          customOptions: {
            '--yes-playlist': null,
            '--flat-playlist': null,
            '--print': listPrintTemplate,
          },
        ),
      );
      final ok = r.status == OperationStatus.success;
      return (
        ids: ids,
        error: ok ? null : (r.errorMessage ?? 'Falha ao ler a playlist'),
      );
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> cancel(String processId) => _yt.cancelDownload(processId);

  @override
  Future<bool> update() async {
    await _init();
    final r = await _yt.updateYoutubeDL();
    debugPrint(
      'RESONANCE yt-dlp update: ${r.status} ${r.version ?? ''} ${r.errorMessage ?? ''}',
    );
    return r.status == OperationStatus.success;
  }
}

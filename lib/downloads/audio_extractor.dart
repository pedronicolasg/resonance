/// Fronteira com o yt-dlp. A implementação real é [YtDlpExtractor]; os testes usam um falso.
library;

import 'package:extractor/extractor.dart';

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

  Future<void> cancel(String processId);

  /// Atualiza o yt-dlp em tempo de execução. Devolve true se conseguiu.
  Future<bool> update();
}

class YtDlpExtractor extends AudioExtractor {
  final _yt = YoutubeDLFlutter.instance;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    final r = await _yt.initialize(); // inclui o FFmpeg embutido do youtubedl-android
    if (!r.success) throw StateError(r.errorMessage ?? 'Falha ao iniciar o yt-dlp');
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
    final sub = _yt.onProgress.where((p) => p.processId == processId).listen((p) => onProgress(p.progress));
    try {
      final r = await _yt.download(DownloadRequest(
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
          '--parse-metadata': '%(channel)s:%(meta_artist)s', // artista = canal
        },
      ));
      return r.status == OperationStatus.success ? null : (r.errorMessage ?? 'Falha no download');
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
    return r.status == OperationStatus.success;
  }
}

// Download real (usa a rede). Rode com:
//   flutter test integration_test/desktop_download_test.dart -d windows
// RESONANCE_TEST_FETCH=1 ignora os instalados e baixa as ferramentas do zero.
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:resonance/downloads/desktop_extractor.dart';
import 'package:resonance/downloads/desktop_tools.dart';
import 'package:resonance/downloads/download_manager.dart';

const _url = 'https://youtu.be/aqz-KE-bpKQ'; // Big Buck Bunny (CC-BY)

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('baixa um MP3 etiquetado e cancelar não deixa sobras', () async {
    final root = Directory.systemTemp.createTempSync('resonance_dl');
    addTearDown(() => root.deleteSync(recursive: true));
    final fresh = Platform.environment['RESONANCE_TEST_FETCH'] == '1';
    final manager = DownloadManager(
      extractor: DesktopExtractor(DesktopTools('${root.path}/tools', environment: fresh ? {
        'PATH': '',
        'SystemRoot': Platform.environment['SystemRoot'] ?? '',
      } : null)),
      dir: '${root.path}/Music/Downloads',
      stagingDir: '${root.path}/parciais',
      notifier: NoDownloadNotifier(),
    );

    await manager.start(_url);
    expect(manager.status, DownloadStatus.done, reason: manager.error);
    final mp3 = Directory(manager.dir).listSync().whereType<File>().single;
    final tags = readMetadata(mp3, getImage: true);
    expect(tags.artist, 'Blender');
    expect(tags.title, contains('Big Buck Bunny'));
    expect(tags.bitrate, 192000);
    expect(tags.pictures, isNotEmpty);
    mp3.deleteSync();

    // Cancela já na conversão (FFmpeg rodando).
    var cancelled = false;
    manager.addListener(() {
      if (!cancelled && manager.status == DownloadStatus.converting) {
        cancelled = true;
        Future.delayed(const Duration(seconds: 1), manager.cancel);
      }
    });
    await manager.start(_url);
    expect(cancelled, isTrue);
    expect(manager.status, DownloadStatus.idle);
    expect(Directory(manager.dir).listSync(), isEmpty);
    final staging = Directory('${root.path}/parciais');
    expect(staging.existsSync() ? staging.listSync(recursive: true).whereType<File>() : [], isEmpty);
  }, timeout: const Timeout(Duration(minutes: 15)));
}

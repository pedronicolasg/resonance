import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/design/design.dart';
import 'package:resonance/downloads/download_sheet.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/downloads/audio_extractor.dart';
import 'package:resonance/downloads/desktop_extractor.dart';
import 'package:resonance/downloads/desktop_tools.dart';
import 'package:resonance/downloads/download_errors.dart';
import 'package:resonance/downloads/download_manager.dart';
import 'package:resonance/downloads/downloaded_library.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

const _url = 'https://youtu.be/abc';
const _sabr =
    'WARNING: SABR\nERROR: unable to download video data: HTTP Error 403: Forbidden';

/// ID3v2.3 com TIT2 ("Oi!"), seguido de um quadro MPEG vazio.
final _mp3 = <int>[
  0x49, 0x44, 0x33, 3, 0, 0, 0, 0, 0, 14, //
  0x54, 0x49, 0x54, 0x32, 0, 0, 0, 4, 0, 0, 0, 0x4f, 0x69, 0x21,
  0xff, 0xfb, 0x90, 0x00, ...List.filled(413, 0),
];

class _Extractor extends AudioExtractor {
  _Extractor(this.results);

  /// Um resultado por tentativa (null = sucesso).
  final List<String?> results;
  int updates = 0;
  int attempts = 0;
  Completer<void>? hold;
  final started = Completer<void>();

  @override
  Future<String?> download({
    required String url,
    required String outputDir,
    required String processId,
    required void Function(double) onProgress,
  }) async {
    final result = results[attempts++];
    final video = Uri.parse(url).queryParameters['v'] ?? 'abc';
    File('$outputDir/musica [abc].jpg').writeAsStringSync('capa solta');
    onProgress(40);
    if (!started.isCompleted) started.complete();
    if (hold != null) await hold!.future;
    if (result == null) {
      File('$outputDir/musica [$video].mp3').writeAsBytesSync(_mp3);
    }
    return result;
  }

  Listing listing = (ids: const [], error: null);

  @override
  Future<Listing> list({
    required String url,
    required String outputDir,
    required String processId,
  }) async => listing;

  @override
  Future<void> cancel(String processId) async => hold?.complete();

  @override
  Future<bool> update() async {
    updates++;
    return true;
  }
}

class _Silent implements DownloadNotifier {
  @override
  Future<void> show(String text, int percent) async {}
  @override
  Future<void> hide() async {}
  int kills = 0;
  @override
  Future<void> killChildren(String workPath) async => kills++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('dl'));
  tearDown(() => root.deleteSync(recursive: true));

  DownloadManager manager(_Extractor e) => DownloadManager(
    extractor: e,
    dir: '${root.path}/Downloads',
    coverDir: '${root.path}/art',
    notifier: _Silent(),
  );

  List<String> files() => [
    for (final f in root.listSync(recursive: true).whereType<File>())
      f.uri.pathSegments.last,
  ];

  test('sucesso deixa só o MP3 e avisa a chave e a playlist', () async {
    final m = manager(_Extractor([null]));
    final calls = <String>[];
    m.onDownloaded = (key, playlist) async => calls.add('$key|$playlist');
    await m.start(_url, playlistId: 'p1');
    expect(m.status, DownloadStatus.done);
    expect(files(), ['musica [abc].mp3']);
    expect(calls, ['Music/Downloads/musica [abc].mp3|p1']);
  });

  test('cancelar não deixa arquivo nem chama a biblioteca', () async {
    final e = _Extractor([null])..hold = Completer<void>();
    final m = manager(e);
    var added = false;
    m.onDownloaded = (_, _) async => added = true;
    final run = m.start(_url);
    await e.started.future;
    await m.cancel();
    await run;
    expect(m.status, DownloadStatus.idle);
    expect(files(), isEmpty);
    expect(added, isFalse);
    expect((m.notifier as _Silent).kills, 1);
  });

  test(
    'download concluído entra na biblioteca e na playlist escolhida',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await PreferencesStore.open();
      final source = FakeLibrarySource(raw: [rawTrack(1)]);
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      final m = manager(_Extractor([null]));
      final app = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: await openTestDb(),
        handler: handler,
        artwork: NoArtwork(),
        downloads: m,
      );
      await app.init();
      final playlist = await app.createPlaylist('Offline');
      await m.start(_url, playlistId: playlist.id);
      expect(app.playlistById(playlist.id)!.keys, [
        'Music/Downloads/musica [abc].mp3',
      ]);
      expect(
        app.tracks.map((t) => t.key),
        contains('Music/Downloads/musica [abc].mp3'),
      );
    },
  );

  test('SABR/403 atualiza o yt-dlp e tenta de novo', () async {
    final e = _Extractor([_sabr, null]);
    final m = manager(e);
    await m.start(_url);
    expect(e.updates, 1);
    expect(m.status, DownloadStatus.done);
  });

  test(
    'SABR persistente vira erro legível e "tentar de novo" funciona',
    () async {
      final e = _Extractor([_sabr, _sabr, null]);
      final m = manager(e);
      await m.start(_url);
      expect(m.status, DownloadStatus.failed);
      expect(m.error, contains('SABR/403'));
      expect(files(), isEmpty);
      await m.retry();
      expect(m.status, DownloadStatus.done);
    },
  );

  test('computador: publicações oficiais e conferência de SHA-256', () {
    expect(releaseFor('yt-dlp', 'windows', arm: false)!.fileName, 'yt-dlp.exe');
    expect(releaseFor('ffmpeg', 'macos', arm: true), isNull);
    final hash = 'a' * 64;
    expect(
      expectedSha256('${'b' * 64}  outro\n$hash *yt-dlp.exe\n', 'yt-dlp.exe'),
      hash,
    );
    expect(
      expectedSha256(
        'Algorithm : SHA256\nHash      : ${'A' * 64}\n',
        'deno.zip',
      ),
      hash,
    );
    expect(expectedSha256('${'b' * 64}  x\n$hash  y\n', 'z'), isNull);
    final args = ytDlpArguments(
      _url,
      'saida',
      const ToolPaths(ytDlp: 'y', ffmpegDir: 'f', deno: 'd'),
    );
    expect(args.sublist(args.length - 2), ['--', _url]);
    expect(args, contains('--ignore-config'));
  });

  testWidgets('computador: o diálogo de download abre e valida o link', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.open();
    final source = FakeLibrarySource();
    final handler = ResonanceHandler(
      engine: FakeEngine(),
      artwork: NoArtwork(),
      persistence: prefs,
    );
    addTearDown(handler.dispose);
    final app = AppController(
      source: source,
      repository: LibraryRepository(source),
      prefs: prefs,
      data: MemoryUserStore(),
      handler: handler,
      artwork: NoArtwork(),
      downloads: manager(_Extractor([null])),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(desktop: true),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDownloadDialog(context, app),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'https://exemplo.com');
    await tester.tap(find.text('Baixar'));
    await tester.pumpAndSettle();
    expect(find.text('Cole um link do YouTube.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  const list = 'https://www.youtube.com/playlist?list=PL1';

  test('playlist baixa faixa a faixa, pula a que falha e "tentar de novo" não repete as prontas', () async {
    final e = _Extractor([null, 'ERROR: Video unavailable', null])
      ..listing = (ids: ['a', 'b', 'c'], error: null);
    final m = manager(e);
    final keys = <String>[];
    m.onDownloaded = (key, playlist) async => keys.add('$key|$playlist');
    await m.start(list, playlistId: 'p1');
    expect(m.status, DownloadStatus.done);
    expect(m.statusText, contains('2 de 3'));
    expect(files(), unorderedEquals(['musica [a].mp3', 'musica [c].mp3']));
    expect(keys, [
      'Music/Downloads/musica [a].mp3|p1',
      'Music/Downloads/musica [c].mp3|p1',
    ]);

    e.results.add(null);
    await m.retry();
    expect(e.attempts, 4);
    expect(m.failures, 0);
    expect(files(), hasLength(3));
  });

  test('cancelar a playlist mantém só as faixas prontas', () async {
    final e = _Extractor([null, null])
      ..listing = (ids: ['a', 'b'], error: null);
    final m = manager(e);
    m.onDownloaded = (_, _) async =>
        e.hold = Completer<void>(); // segura a segunda
    final run = m.start(list);
    while (e.attempts < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await m.cancel();
    await run;
    expect(m.status, DownloadStatus.idle);
    expect(files(), ['musica [a].mp3']);
  });

  test('sem internet a playlist para na primeira falha', () async {
    final e = _Extractor(['ERROR: getaddrinfo failed'])
      ..listing = (ids: ['a', 'b'], error: null);
    final m = manager(e);
    await m.start(list);
    expect(m.status, DownloadStatus.failed);
    expect(e.attempts, 1);
  });

  test('três recusas seguidas no começo param a playlist', () async {
    final e = _Extractor(List.filled(6, _sabr))
      ..listing = (ids: ['a', 'b', 'c', 'd'], error: null);
    final m = manager(e);
    await m.start(list);
    expect(m.status, DownloadStatus.failed);
    expect(m.item, 3);
    expect(e.updates, 1);
  });

  test('reconhece links de playlist', () {
    expect(playlistLink(list), PlaylistLink.only);
    expect(
      playlistLink('https://youtu.be/abc?list=PL1'),
      PlaylistLink.optional,
    );
    expect(
      playlistLink('https://www.youtube.com/watch?v=abc&list=RDabc'),
      PlaylistLink.none,
    );
    expect(playlistLink(_url), PlaylistLink.none);
    expect(listedId('RESONANCE-ID:abc\r'), 'abc');
  });

  test('só aceita links do YouTube', () {
    expect(youtubeUrl('Olha: http://youtu.be/abc'), 'https://youtu.be/abc');
    expect(youtubeUrl('https://exemplo.com/a'), isNull);
    expect(youtubeUrl('--exec rm'), isNull);
    expect(
      isExtractionError('WARNING: SABR\nERROR: Video unavailable'),
      isFalse,
    );
  });

  test('biblioteca inclui as baixadas além do MediaStore', () async {
    final dir = Directory('${root.path}/Downloads')..createSync();
    File('${dir.path}/x.mp3').writeAsBytesSync(_mp3);
    final repo = LibraryRepository(FakeLibrarySource(raw: [rawTrack(1)]))
      ..downloaded = () => scanDownloads(dir.path, '${root.path}/art');
    final tracks = await repo.load();
    expect(tracks.map((t) => t.key), [
      'Music/faixa1.mp3',
      'Music/Downloads/x.mp3',
    ]);
    expect(tracks.last.title, 'Oi!');
    expect(tracks.last.id, isNegative);
    expect(tracks.last.uri, startsWith('file:///'));
  });
}

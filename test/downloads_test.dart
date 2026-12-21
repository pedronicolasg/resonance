import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/design/design.dart';
import 'package:resonance/downloads/download_indicator.dart';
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
  final List<String> finished = [];
  @override
  Future<void> finish(String text) async => finished.add(text);

  @override
  Future<void> show(String text, int percent) async {}
  @override
  Future<void> hide() async {}
  int kills = 0;
  @override
  Future<void> killChildren(String workPath) async => kills++;
}

/// Gerente com o estado controlado pelo teste (sem arquivos, sem relógio).
class _Scripted extends DownloadManager {
  _Scripted(String dir)
    : super(extractor: _Extractor([null]), dir: dir, notifier: _Silent());

  void emit(
    DownloadStatus s, {
    double percent = 0,
    int item = 0,
    int total = 0,
    String? error,
  }) {
    status = s;
    this.percent = percent;
    this.item = item;
    this.total = total;
    this.error = error;
    notifyListeners();
  }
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

  test('o andamento geral soma as faixas da playlist', () async {
    final e = _Extractor([null, null])
      ..listing = (ids: ['a', 'b'], error: null)
      ..hold = Completer<void>();
    final m = manager(e);
    expect(m.progress, isNull);
    final run = m.start(list);
    await e.started.future;
    // Primeira faixa, 40%: 40% de 1/2.
    expect(m.item, 1);
    expect(m.progress, closeTo(0.2, 0.001));
    e.hold!.complete();
    await run;
  });

  test(
    'ao terminar, o resultado vai para quem saiu do app (mas não ao cancelar)',
    () async {
      final ok = manager(_Extractor([null]));
      await ok.start(_url);
      expect((ok.notifier as _Silent).finished, hasLength(1));
      expect(
        (ok.notifier as _Silent).finished.single,
        contains('Download concluído'),
      );

      final bad = manager(_Extractor(['ERROR: Video unavailable']));
      await bad.start(_url);
      expect((bad.notifier as _Silent).finished, hasLength(1));

      final e = _Extractor([null])..hold = Completer<void>();
      final cancelled = manager(e);
      final run = cancelled.start(_url);
      await e.started.future;
      await cancelled.cancel();
      await run;
      expect((cancelled.notifier as _Silent).finished, isEmpty);
    },
  );

  group('ícone flutuante de download', () {
    late _Scripted scripted;
    late AppController app;
    late int opened;
    late List<String> notices;

    Future<void> pumpIndicator(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await PreferencesStore.open();
      final source = FakeLibrarySource();
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      scripted = _Scripted('${root.path}/Downloads');
      app = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: MemoryUserStore(),
        handler: handler,
        artwork: NoArtwork(),
        downloads: scripted,
      );
      opened = 0;
      notices = [];
      app.notices.listen(notices.add);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Stack(
            children: [
              const SizedBox.expand(),
              DownloadIndicator(app: app, onOpen: () => opened++),
            ],
          ),
        ),
      );
    }

    double? ring(WidgetTester tester) => tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .value;

    testWidgets(
      'só aparece durante o download e mostra o progresso em volta do ícone',
      (tester) async {
        await pumpIndicator(tester);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        scripted.emit(DownloadStatus.preparing);
        await tester.pump();
        expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);
        expect(ring(tester), isNull); // ainda sem medida: indeterminado

        scripted.emit(DownloadStatus.downloading, percent: 40);
        await tester.pump();
        expect(ring(tester), closeTo(0.4, 0.001));

        // Playlist: o anel conta o conjunto e a legenda diz em qual faixa está.
        scripted.emit(
          DownloadStatus.downloading,
          percent: 50,
          item: 2,
          total: 4,
        );
        await tester.pump();
        expect(ring(tester), closeTo(0.375, 0.001));
        expect(find.text('2/4'), findsOneWidget);

        scripted.emit(DownloadStatus.done, total: 4, item: 4);
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        // O usuário é avisado do resultado mesmo estando em outra tela.
        expect(notices, [contains('Playlist concluída')]);

        scripted.emit(DownloadStatus.preparing);
        scripted.emit(DownloadStatus.failed, error: 'sem internet');
        await tester.pump();
        expect(notices.last, contains('sem internet'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('tocar abre os detalhes e dá para arrastar para outro canto', (
      tester,
    ) async {
      await pumpIndicator(tester);
      scripted.emit(DownloadStatus.downloading, percent: 10);
      await tester.pump();

      final before = tester.getCenter(find.byType(CircularProgressIndicator));
      await tester.drag(
        find.byType(CircularProgressIndicator),
        const Offset(-120, -80),
      );
      await tester.pump();
      final after = tester.getCenter(find.byType(CircularProgressIndicator));
      expect(after.dx, lessThan(before.dx - 80));
      expect(after.dy, lessThan(before.dy - 40));
      expect(opened, 0);

      await tester.tap(find.byType(CircularProgressIndicator));
      await tester.pump();
      expect(opened, 1);
    });
  });

  testWidgets('computador: ao baixar, o diálogo se fecha e o app fica livre', (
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
      downloads: _Scripted('${root.path}/Downloads'),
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
    expect(find.text('Baixar para ouvir offline'), findsOneWidget);
    await tester.enterText(find.byType(TextField), _url);
    await tester.tap(find.text('Baixar'));
    await tester.pumpAndSettle();
    // O download começou por conta própria e o diálogo não prende o usuário.
    expect(find.text('Baixar para ouvir offline'), findsNothing);
    expect(find.text('abrir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

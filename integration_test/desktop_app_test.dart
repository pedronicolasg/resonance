import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:resonance/app.dart';
import 'package:resonance/data/artwork_cache.dart';
import 'package:resonance/data/desktop_library_source.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/music_scope.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/desktop/window_host.dart';
import 'package:resonance/player/media_kit_engine.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/fakes.dart' show MemoryUserStore;

/// Dirige o app de computador de verdade (biblioteca em disco, mpv, interface):
/// `RESONANCE_TEST_AUDIO=<pasta> RESONANCE_SHOTS=<pasta de capturas> flutter test integration_test/desktop_app_test.dart -d windows`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['RESONANCE_TEST_AUDIO'];
  final shots = Platform.environment['RESONANCE_SHOTS'];
  if (root == null) {
    test('defina RESONANCE_TEST_AUDIO', () {}, skip: 'sem áudios de teste');
    return;
  }
  MediaKit.ensureInitialized();
  final boundary = GlobalKey();

  Future<void> shot(WidgetTester tester, String name) async {
    if (shots == null) return;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      final ro =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await ro.toImage(pixelRatio: 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(shots).create(recursive: true);
      await File('$shots/$name.png').writeAsBytes(data!.buffer.asUint8List());
    });
  }

  /// Espera (de verdade, fora do relógio falso) até [cond] valer.
  Future<void> until(
    WidgetTester tester,
    bool Function() cond, {
    int seconds = 6,
  }) async {
    for (var i = 0; i < seconds * 10 && !cond(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
  }

  testWidgets('percorre o app de computador', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.open();
    final support = Directory.systemTemp.createTempSync('resonance_it');
    addTearDown(() => support.deleteSync(recursive: true));
    final source = DesktopLibrarySource(
      musicDir: Directory(root),
      supportDir: support,
    );
    final artwork = ArtworkCache(source);
    final engine = MediaKitEngine();
    addTearDown(engine.dispose);
    final handler = ResonanceHandler(
      engine: engine,
      artwork: artwork,
      persistence: prefs,
    );
    final app = AppController(
      source: source,
      repository: LibraryRepository(source, uriValidator: isFileUri),
      prefs: prefs,
      data: MemoryUserStore(),
      handler: handler,
      artwork: artwork,
    );

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ResonanceApp(controller: app, host: NoopWindowHost()),
      ),
    );
    // A varredura roda em outro isolate: espera de verdade, não só quadros.
    for (var i = 0; i < 60 && app.status != LibraryStatus.ready; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
    }
    expect(app.status, LibraryStatus.ready);
    expect(app.tracks.length, greaterThanOrEqualTo(30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    // O app abre no Início; a lista de músicas está um clique depois.
    await tester.tap(find.text('Músicas').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '01-biblioteca');

    // duplo clique na primeira linha: toca de verdade
    await tester.tap(find.text('Faixa 1 de Maré Alta').first);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Faixa 1 de Maré Alta').first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(handler.currentTrack, isNotNull);
    expect(handler.playbackState.value.playing, isTrue);
    await shot(tester, '02-tocando');

    // Espaço pausa e toca; Ctrl+→ avança
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await until(tester, () => !handler.playbackState.value.playing);
    expect(handler.playbackState.value.playing, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await until(tester, () => handler.playbackState.value.playing);
    expect(handler.playbackState.value.playing, isTrue);
    final before = handler.currentTrack!.key;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await until(tester, () => handler.currentTrack!.key != before);
    expect(handler.currentTrack!.key, isNot(before));

    // volume
    await app.setVolume(0.5);
    expect(engine.volume, 0.5);

    // painel da fila e da letra
    await tester.tap(find.byTooltip('Fila de reprodução'));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '03-fila');
    await tester.tap(find.byTooltip('Letra'));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '04-letra');
    await tester.tap(find.byTooltip('Minimizar letra'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Tocando'));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '05-tocando-agora');
    await tester.tap(find.byTooltip('Fechar painel'));
    await tester.pump(const Duration(milliseconds: 300));

    // álbuns, detalhe do álbum, artistas
    await tester.tap(find.text('Álbuns'));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '06-albuns');
    await tester.tap(find.text('Primeiro Ato').first);
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '07-album');
    await tester.tap(find.text('Artistas'));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '08-artistas');

    // playlist: cria, adiciona pelo menu de contexto, abre
    final p = await app.createPlaylist('Treino');
    await app.addToPlaylist(p.id, [for (final t in app.tracks.take(6)) t.key]);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Treino'));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '09-playlist');

    // menu de contexto (botão direito)
    await tester.tap(find.text('Músicas').first);
    await tester.pump(const Duration(milliseconds: 400));
    final row = find.text('Faixa 1 de Primeiro Ato').first;
    await tester.tap(row, buttons: kSecondaryButton);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Adicionar à playlist…'), findsOneWidget);
    await shot(tester, '10-menu');
    await tester.tapAt(const Offset(700, 400));
    await tester.pump(const Duration(milliseconds: 300));

    // busca
    await tester.enterText(find.byType(TextField).first, 'lua');
    await tester.pump(const Duration(milliseconds: 400));
    expect(app.visible.every((t) => t.artist == 'Lua Cheia'), isTrue);
    await shot(tester, '11-busca');
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump(const Duration(milliseconds: 200));

    // ajustes
    await tester.tap(find.text('Ajustes'));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '12-ajustes');

    await tester.tap(find.text('Músicas').first);
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '13-biblioteca');

    await handler.stop();
    await source.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}

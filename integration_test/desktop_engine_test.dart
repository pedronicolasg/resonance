import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:resonance/data/desktop_library_source.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/music_scope.dart';
import 'package:resonance/player/media_kit_engine.dart';
import 'package:resonance/player/player_engine.dart';

/// Roda o motor mpv e a leitura de tags de verdade (precisa do plugin nativo):
/// `RESONANCE_TEST_AUDIO=<pasta com áudios> flutter test integration_test -d windows`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['RESONANCE_TEST_AUDIO'];
  if (root == null) {
    test('defina RESONANCE_TEST_AUDIO', () {}, skip: 'sem áudios de teste');
    return;
  }
  MediaKit.ensureInitialized();
  String uri(String rel) => Uri.file('$root/$rel').toString();

  group('biblioteca', () {
    test('varre a pasta, lê as tags e valida o escopo', () async {
      final support = Directory.systemTemp.createTempSync('resonance_support');
      addTearDown(() => support.deleteSync(recursive: true));
      final source = DesktopLibrarySource(
        musicDir: Directory(root),
        supportDir: support,
      );
      final repo = LibraryRepository(source, uriValidator: isFileUri);
      final tracks = await repo.load();
      for (final t in tracks) {
        // ignore: avoid_print
        print(
          '${t.relativePath}${t.displayName} | ${t.title} | ${t.artist} | ${t.album} | ${t.duration} | #${t.trackNumber} ${t.year}',
        );
      }
      expect(tracks.length, greaterThanOrEqualTo(5));
      final la = tracks.firstWhere((t) => t.displayName == '01-tom-la.mp3');
      expect(la.title, 'Tom Lá');
      expect(la.artist, 'Banda Um');
      expect(la.album, 'Álbum Azul');
      expect(la.trackNumber, 1);
      expect(la.year, 2021);
      expect(la.relativePath, 'Music/Rock/');
      expect(la.duration.inSeconds, inInclusiveRange(5, 7));
      final art = await source.artworkPath(la.id);
      expect(art, isNotNull);
      expect(File(art!).lengthSync(), greaterThan(100));
      // Capa da pasta (cover.jpg) para quem não tem capa embutida.
      final flac = tracks.firstWhere((t) => t.displayName == 'flac-mi.flac');
      expect(await source.artworkPath(flac.id), isNotNull);
      // Segunda varredura usa o cache e devolve o mesmo resultado.
      expect((await repo.load()).length, tracks.length);
      await source.dispose();
    });
  });

  group('motor mpv', () {
    test(
      'toca, avança sem pausa (gapless) e falha em arquivo quebrado',
      () async {
        final engine = MediaKitEngine();
        addTearDown(engine.dispose);
        final seen = <EngineProcessing>[];
        final sub = engine.states.listen((s) => seen.add(s.processing));
        addTearDown(sub.cancel);

        await engine.load(uri('Rock/01-tom-la.mp3'));
        expect(engine.state.processing, EngineProcessing.ready);
        await engine.prepareNext(uri('Rock/02-tom-si.mp3'));
        await engine.play();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        expect(engine.state.playing, isTrue);
        expect(
          engine.state.position,
          greaterThan(const Duration(milliseconds: 700)),
        );

        await engine.seek(const Duration(seconds: 4));
        seen.clear();
        await engine.advanced.first.timeout(const Duration(seconds: 8));
        await Future<void>.delayed(const Duration(milliseconds: 800));
        expect(
          seen.contains(EngineProcessing.completed),
          isFalse,
          reason: 'gapless não pode sinalizar fim de faixa',
        );
        expect(engine.state.playing, isTrue);
        expect(engine.state.position, lessThan(const Duration(seconds: 3)));

        // sem próxima: a faixa termina
        await engine.seek(const Duration(seconds: 5));
        await engine.states
            .firstWhere((s) => s.processing == EngineProcessing.completed)
            .timeout(const Duration(seconds: 6));

        await expectLater(
          engine.load('$root/Rock/quebrado.mp3'),
          throwsA(isA<PlayerLoadException>()),
        );
        await expectLater(
          engine.load('$root/nao-existe.mp3'),
          throwsA(isA<PlayerLoadException>()),
        );
      },
    );

    test('formatos flac, aac e ogg, velocidade, volume e efeitos', () async {
      final engine = MediaKitEngine();
      addTearDown(engine.dispose);
      for (final f in [
        'Jazz/flac-mi.flac',
        'Jazz/aac-la.m4a',
        'sem-tags.ogg',
      ]) {
        await engine.load(uri(f));
        expect(engine.state.processing, EngineProcessing.ready, reason: f);
      }
      await engine.setSpeed(1.5);
      expect(engine.speed, 1.5);
      await engine.setVolume(0.4);
      expect(engine.volume, 0.4);
      await engine.applyEffects(
        const AudioFx(eqEnabled: true, gains: [6, 3, 0, -3, -6], loudnessDb: 4),
      );
      expect(
        MediaKitEngine.filterChain(
          const AudioFx(eqEnabled: true, gains: [6, 0, 0, 0, 0]),
        ),
        contains('equalizer=f=60'),
      );
      await engine.play();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(engine.state.playing, isTrue);
      await engine.pause();
      expect(engine.state.playing, isFalse);
      final info = await engine.equalizerInfo();
      expect(info!.frequencies.length, 5);
    });

    test('crossfade passa para a próxima faixa', () async {
      final engine = MediaKitEngine();
      addTearDown(engine.dispose);
      engine.crossfade = const Duration(seconds: 1);
      await engine.load(uri('Rock/01-tom-la.mp3'));
      await engine.prepareNext(uri('Rock/02-tom-si.mp3'));
      await engine.play();
      await engine.seek(const Duration(milliseconds: 3500));
      await engine.advanced.first.timeout(const Duration(seconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(engine.state.playing, isTrue);
      expect(engine.state.processing, EngineProcessing.ready);
    });
  });
}

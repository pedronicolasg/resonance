import 'dart:io';
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/painting.dart' show Color, HSLColor;
import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/core/cover_color.dart';
import 'package:resonance/core/eq_presets.dart';
import 'package:resonance/core/lyrics.dart';
import 'package:resonance/data/collections.dart';
import 'package:resonance/data/app_database.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/player/queue_model.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:resonance/state/browse_tree.dart';
import 'package:resonance/ui/screens/settings_screen.dart' show appVersion;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  group('Handler: velocidade, sleep timer e transições', () {
    late FakeEngine engine;
    late MemoryPersistence store;
    late ResonanceHandler handler;
    late List<Track> tracks;

    setUp(() {
      engine = FakeEngine();
      store = MemoryPersistence();
      handler = ResonanceHandler(
        engine: engine,
        artwork: NoArtwork(),
        persistence: store,
      );
      tracks = List.generate(4, (i) => makeTrack(i + 1));
    });
    tearDown(() => handler.dispose());

    test(
      'velocidade chega ao motor, ao estado de reprodução e é salva',
      () async {
        await handler.playQueue(tracks, 0);
        await handler.setSpeed(1.5);
        expect(engine.speed, 1.5);
        expect(handler.playbackState.value.speed, 1.5);
        expect(store.speed, 1.5);
        await handler.setSpeed(9); // fora do limite
        expect(engine.speed, 2.0);
      },
    );

    test('timer de sono pausa a música no tempo marcado', () async {
      await handler.playQueue(tracks, 0);
      handler.startSleepTimer(const Duration(milliseconds: 40));
      expect(handler.sleep.value.active, isTrue);
      expect(handler.playbackState.value.playing, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.sleep.value.active, isFalse);
    });

    test('cancelar o timer de sono mantém a música tocando', () async {
      await handler.playQueue(tracks, 0);
      handler.startSleepTimer(const Duration(milliseconds: 40));
      handler.cancelSleepTimer();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(handler.playbackState.value.playing, isTrue);
    });

    test(
      'sleep ao fim da faixa: para e deixa a próxima pronta, sem tocar',
      () async {
        await handler.playQueue(tracks, 0);
        handler.sleepAtTrackEnd();
        expect(engine.prepared, isNull); // sem emenda: o motor não pula sozinho
        engine.complete();
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(handler.sleep.value.active, isFalse);
        expect(handler.playbackState.value.playing, isFalse);
        expect(handler.currentTrack, tracks[1]);
      },
    );

    test(
      'gapless: a próxima é preparada e a troca automática atualiza a faixa',
      () async {
        await handler.playQueue(tracks, 0);
        expect(engine.prepared, tracks[1].uri);
        engine.advance();
        await Future<void>.delayed(Duration.zero);
        expect(handler.currentTrack, tracks[1]);
        expect(handler.mediaItem.value?.id, tracks[1].uri);
        expect(engine.prepared, tracks[2].uri);
      },
    );

    test(
      'sem próxima, repetir uma ou gapless desligado: nada é preparado',
      () async {
        await handler.playQueue(tracks, 3);
        expect(engine.prepared, isNull); // fim da fila
        await handler.playQueue(tracks, 0);
        await handler.setRepeatMode(AudioServiceRepeatMode.one);
        expect(engine.prepared, isNull);
        await handler.setRepeatMode(AudioServiceRepeatMode.all);
        expect(engine.prepared, tracks[1].uri);
        handler.gapless = false;
        expect(engine.prepared, isNull);
        handler.crossfade = const Duration(seconds: 4);
        expect(
          engine.prepared,
          tracks[1].uri,
        ); // crossfade também precisa da próxima
      },
    );

    test('a fila alterada reprepara a próxima', () async {
      await handler.playQueue(tracks.sublist(0, 2), 0);
      expect(engine.prepared, tracks[1].uri);
      handler.playNext(tracks[3]);
      expect(engine.prepared, tracks[3].uri);
    });

    test(
      'conta uma reprodução após 30 s (ou metade da faixa), uma vez só',
      () async {
        final played = <Track>[];
        handler.onTrackPlayed = played.add;
        await handler.playQueue(tracks, 0);
        engine.emitPosition(const Duration(seconds: 1));
        await Future<void>.delayed(Duration.zero);
        engine.emitPosition(const Duration(seconds: 20));
        await Future<void>.delayed(Duration.zero);
        expect(played, isEmpty);
        engine.emitPosition(const Duration(seconds: 31));
        engine.emitPosition(const Duration(seconds: 40));
        await Future<void>.delayed(Duration.zero);
        expect(played, [tracks[0]]);
      },
    );

    test(
      'retomar uma faixa já avançada não conta como nova reprodução',
      () async {
        final played = <Track>[];
        handler.onTrackPlayed = played.add;
        await handler.restore(
          tracks: tracks,
          index: 0,
          position: const Duration(seconds: 90),
          shuffle: false,
          repeat: RepeatMode.off,
        );
        await handler.play();
        engine.emitPosition(const Duration(seconds: 95));
        await Future<void>.delayed(Duration.zero);
        expect(played, isEmpty);
      },
    );

    test('botão do fone: 1 toque alterna, 2 pulam, 3 voltam', () async {
      await handler.playQueue(tracks, 1);
      await handler.click();
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(handler.playbackState.value.playing, isFalse);

      await handler.click();
      await handler.click();
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(handler.currentTrack, tracks[2]);

      await handler.click();
      await handler.click();
      await handler.click();
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(handler.currentTrack, tracks[1]);
    });

    test(
      'seleção em lote: tocar a seguir e adicionar à fila mantêm a ordem',
      () async {
        await handler.playQueue(tracks.sublist(0, 1), 0);
        handler.playNextAll([tracks[1], tracks[2]]);
        handler.enqueueAll([tracks[3]]);
        expect(handler.model.items.map((t) => t.id), [1, 2, 3, 4]);
      },
    );
  });

  group('Controlador: listas automáticas, grupos, letras e atalhos', () {
    late FakeLibrarySource source;
    late AppController app;
    late FakeEngine engine;
    late AppDatabase testDb;

    Future<AppController> build() async {
      final prefs = await PreferencesStore.open();
      engine = FakeEngine();
      final handler = ResonanceHandler(
        engine: engine,
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      final a = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: testDb,
        handler: handler,
        artwork: NoArtwork(),
      );
      await a.init();
      return a;
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      testDb = await openTestDb();
      source = FakeLibrarySource(
        raw: [
          rawTrack(
            1,
            title: 'Alfa',
            artist: 'Ana',
            album: 'Disco A',
            dateAdded: 100,
            track: 2,
          ),
          rawTrack(
            2,
            title: 'Beta',
            artist: 'Ana',
            album: 'Disco A',
            dateAdded: 300,
            track: 1,
          ),
          rawTrack(
            3,
            title: 'Gama',
            artist: 'Bruno',
            album: 'Disco B',
            dateAdded: 200,
          ),
          rawTrack(4, title: 'Delta', artist: 'Ana', album: 'Disco C'),
        ],
      );
      app = await build();
    });

    test(
      'adicionadas recentemente: mais novas primeiro, sem data ficam de fora',
      () {
        expect(app.autoTracks(AutoList.recentlyAdded).map((t) => t.title), [
          'Beta',
          'Gama',
          'Alfa',
        ]);
      },
    );

    test('mais tocadas e tocadas recentemente vêm do contador salvo', () async {
      Future<void> play(String title) async {
        app.handler.onTrackPlayed!(
          app.tracks.firstWhere((t) => t.title == title),
        );
        await Future<void>.delayed(
          const Duration(milliseconds: 3),
        ); // relógios distintos
      }

      await play('Gama');
      await play('Alfa');
      await play('Gama');
      expect(app.autoTracks(AutoList.mostPlayed).map((t) => t.title), [
        'Gama',
        'Alfa',
      ]);
      expect(app.autoTracks(AutoList.recentlyPlayed).first.title, 'Gama');
      expect(app.stats['Music/faixa3.mp3']!.plays, 2);

      expect((await testDb.loadAll()).stats['Music/faixa3.mp3']!.plays, 2);
      // reabrir o app mantém o histórico
      final again = await build();
      expect(again.stats['Music/faixa3.mp3']!.plays, 2);
    });

    test(
      'álbuns e artistas agrupam, ordenam e usam o nome mesmo sem acento',
      () {
        expect(app.albums.map((g) => g.name), [
          'Disco A',
          'Disco B',
          'Disco C',
        ]);
        expect(app.albums.first.tracks.map((t) => t.title), [
          'Beta',
          'Alfa',
        ]); // pelo nº da faixa
        expect(app.albums.first.subtitle, 'Ana');
        expect(app.artists.map((g) => g.name), ['Ana', 'Bruno']);
        expect(app.artists.first.subtitle, '2 álbuns');
        expect(app.artistNamed('ANA')!.tracks.length, 3);
        expect(app.albumNamed('disco b')!.tracks.single.title, 'Gama');
        expect(app.albumNamed('inexistente'), isNull);
      },
    );

    test('grupos misturando artistas viram "Vários artistas"', () {
      final groups = groupAlbums([
        makeTrack(1),
        Track.fromMap(rawTrack(2, artist: 'Outro')),
      ]);
      expect(groups.single.subtitle, 'Vários artistas');
    });

    test('filtro de favoritas na biblioteca', () async {
      await app.toggleFavorite(
        app.tracks.firstWhere((t) => t.title == 'Delta'),
      );
      app.setFavoritesOnly(true);
      expect(app.visible.map((t) => t.title), ['Delta']);
      app.setQuery('zzz');
      expect(app.visible, isEmpty);
      app.setQuery('');
      app.setFavoritesOnly(false);
      expect(app.visible.length, 4);
    });

    test('favoritar em lote', () async {
      await app.addFavorites(app.tracks.take(2));
      expect(app.favorites.length, 2);
    });

    test(
      'playlist com arquivo ausente lista o que sumiu e permite limpar',
      () async {
        final p = await app.createPlaylist(
          'Mix',
          keys: ['Music/faixa1.mp3', 'Music/sumiu.mp3'],
        );
        expect(app.tracksOf(p).length, 1);
        expect(app.missingOf(p), ['Music/sumiu.mp3']);
        await app.removeMissingFromPlaylist(p.id);
        expect(app.playlistById(p.id)!.keys, ['Music/faixa1.mp3']);
      },
    );

    test(
      'letras: salvar texto, interpretar LRC, importar de arquivo e remover',
      () async {
        final t = app.tracks.first;
        expect(app.lyricsOf(t), isNull);
        await app.setLyrics(t.key, '[00:01.00]primeira\n[00:05.50]segunda');
        expect(app.lyricsOf(t)!.synced, isTrue);
        expect(app.lyricsOf(t)!.lines.length, 2);

        source.lyricsToPick = 'só texto\nsem tempo';
        expect(await app.importLyrics(t.key), isTrue);
        expect(app.lyricsOf(t)!.synced, isFalse);

        expect((await testDb.loadAll()).lyrics[t.key], contains('só texto'));

        source.lyricsToPick = null;
        expect(
          await app.importLyrics(t.key),
          isFalse,
        ); // cancelado mantém a letra

        await app.setLyrics(t.key, '   ');
        expect(app.lyricsOf(t), isNull);
      },
    );

    test(
      'atalho "aleatório" toca tudo em ordem aleatória; "continuar" retoma',
      () async {
        await app.runLaunchAction('shuffle');
        expect(app.handler.model.length, 4);
        expect(app.handler.model.shuffle, isTrue);
        expect(engine.state.playing, isTrue);

        await app.handler.pause();
        source.handler!('launch:resume');
        await Future<void>.delayed(Duration.zero);
        expect(engine.state.playing, isTrue);
      },
    );

    test(
      'atalho recebido na abertura do app é consumido uma única vez',
      () async {
        source.launchAction = 'shuffle';
        final a = await build();
        expect(a.handler.model.shuffle, isTrue);
        expect(await source.takeLaunchAction(), isNull);
      },
    );

    test('ajustes de reprodução persistem e chegam ao handler', () async {
      await app.setCrossfade(5);
      await app.setGapless(false);
      await app.setSpeed(1.25);
      await app.setAudioFx(
        const AudioFx(
          eqEnabled: true,
          preset: 'rock',
          gains: [3, 2, 0, 2, 3],
          loudnessDb: 4,
        ),
      );
      expect(engine.crossfade, const Duration(seconds: 5));
      expect(app.handler.gapless, isFalse);
      expect(engine.speed, 1.25);
      expect(engine.lastFx!.loudnessDb, 4);

      final again = await build();
      expect(again.crossfadeSec, 5);
      expect(again.gapless, isFalse);
      expect(again.speed, 1.25);
      expect(again.fx.preset, 'rock');
      expect(again.fx.gains, [3, 2, 0, 2, 3]);
      expect(engine.lastFx!.eqEnabled, isTrue);
    });

    test('voltar ao app não refaz a leitura se acabou de ler', () async {
      source.raw = [rawTrack(1)];
      await app.onResumed();
      expect(app.tracks.length, 4); // leitura recente: nada mudou
      await app.scan();
      expect(app.tracks.length, 1);
    });

    test('widget da tela inicial recebe faixa e estado', () async {
      await app.playList(app.tracks, 0);
      await Future<void>.delayed(Duration.zero);
      expect(source.widgetUpdates.any((u) => u.endsWith('|true')), isTrue);
      await app.handler.pause();
      await Future<void>.delayed(Duration.zero);
      expect(source.widgetUpdates.last.endsWith('|false'), isTrue);
    });
  });

  group('Árvore para Android Auto', () {
    late AppController app;
    late BrowseTree tree;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final source = FakeLibrarySource(
        raw: [
          rawTrack(1, title: 'Alfa', artist: 'Ana', album: 'Disco A'),
          rawTrack(2, title: 'Beta', artist: 'Ana', album: 'Disco A'),
          rawTrack(3, title: 'Gama', artist: 'Bruno', album: 'Disco B'),
        ],
      );
      final prefs = await PreferencesStore.open();
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      app = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: await openTestDb(),
        handler: handler,
        artwork: NoArtwork(),
      );
      await app.init();
      tree = BrowseTree(app);
    });

    test('raiz tem as seções e cada seção lista seus itens', () async {
      final root = tree.children(BrowseTree.rootId);
      expect(root.map((i) => i.title), contains('Álbuns'));
      expect(root.every((i) => i.playable == false), isTrue);
      expect(tree.children('albums').map((i) => i.title), [
        'Disco A',
        'Disco B',
      ]);
      expect(tree.children('artists').map((i) => i.title), ['Ana', 'Bruno']);
      expect(tree.children('songs').map((i) => i.title), [
        'Alfa',
        'Beta',
        'Gama',
      ]);
      expect(tree.children('songs').every((i) => i.playable == true), isTrue);
      final p = await app.createPlaylist('Lista', keys: ['Music/faixa3.mp3']);
      expect(tree.children('playlists').single.id, 'pl:${p.id}');
      expect(tree.children('pl:${p.id}').single.title, 'Gama');
    });

    test('tocar um item usa o contexto de onde ele veio como fila', () async {
      final item = tree.children('album:Disco A').last; // Beta
      await tree.play(item.id);
      expect(app.handler.model.items.map((t) => t.title), ['Alfa', 'Beta']);
      expect(app.handler.currentTrack!.title, 'Beta');
      await tree.play('lixo'); // id inválido é ignorado
      expect(app.handler.currentTrack!.title, 'Beta');
    });
  });

  group('Letras (LRC)', () {
    test('várias marcas por linha, offset e ordenação', () {
      final l = parseLyrics(
        '[ar:Alguém]\n[offset:+500]\n[00:10.00][00:20.5]refrão\n[00:02]início\n',
      );
      expect(l.synced, isTrue);
      expect(l.lines.map((e) => e.text), ['início', 'refrão', 'refrão']);
      expect(l.lines.first.time, const Duration(milliseconds: 2500));
      expect(l.lines[2].time, const Duration(milliseconds: 21000));
    });

    test('linha ativa por posição', () {
      final l = parseLyrics('[00:05.00]a\n[00:10.00]b\n[00:15.00]c');
      expect(l.activeIndex(Duration.zero), -1);
      expect(l.activeIndex(const Duration(seconds: 5)), 0);
      expect(l.activeIndex(const Duration(seconds: 12)), 1);
      expect(l.activeIndex(const Duration(minutes: 5)), 2);
    });

    test(
      'texto simples mantém estrofes e dispensa linhas vazias nas pontas',
      () {
        final l = parseLyrics('\n\nlinha 1\n\nlinha 2\r\n\n');
        expect(l.synced, isFalse);
        expect(l.lines.map((e) => e.text), ['linha 1', '', 'linha 2']);
      },
    );

    test('vazio', () => expect(parseLyrics('  ').isEmpty, isTrue));
  });

  group('Equalizador e cores', () {
    test('preset é distribuído entre as bandas do aparelho', () {
      final rock = presetById('rock')!;
      expect(expandPreset(rock.shape, 5), rock.shape);
      final three = expandPreset(rock.shape, 3);
      expect(three.length, 3);
      expect(three.first, 5);
      expect(three.last, 5);
      expect(expandPreset(rock.shape, 5, max: 4).every((g) => g <= 4), isTrue);
      expect(expandPreset(rock.shape, 0), isEmpty);
      expect(presetById('nao-existe'), isNull);
      expect(formatHz(910), '910 Hz');
      expect(formatHz(3600), '3.6 kHz');
      expect(formatHz(14000), '14 kHz');
    });

    Uint8List solid(int r, int g, int b, {int n = 64}) => Uint8List.fromList([
      for (var i = 0; i < n; i++) ...[r, g, b, 255],
    ]);

    test('cor de destaque ignora cinzas e acha o matiz dominante', () {
      final red = pickAccent(solid(220, 30, 30))!;
      expect(red.r, greaterThan(red.b));
      expect(pickAccent(solid(128, 128, 128)), isNull);
      expect(pickAccent(solid(250, 250, 250)), isNull);
      final mixed = Uint8List.fromList([
        ...solid(30, 30, 220, n: 40),
        ...solid(220, 30, 30, n: 10),
      ]);
      final blue = pickAccent(mixed)!;
      expect(blue.b, greaterThan(blue.r));
    });
  });

  group('Paleta da capa', () {
    Uint8List solid(int r, int g, int b, {int n = 64}) => Uint8List.fromList([
      for (var i = 0; i < n; i++) ...[r, g, b, 255],
    ]);

    test('acha a cor dominante e uma segunda cor bem diferente', () {
      final two = Uint8List.fromList([
        ...solid(30, 30, 220, n: 40), // azul
        ...solid(220, 30, 30, n: 20), // vermelho
        ...solid(30, 220, 30, n: 2), // verde: pouco peso, fica de fora
      ]);
      final pal = pickPalette(two);
      expect(pal.primary!.b, greaterThan(pal.primary!.r));
      expect(pal.secondary!.r, greaterThan(pal.secondary!.b));
    });

    test('cores vizinhas não viram segunda cor', () {
      final close = Uint8List.fromList([
        ...solid(220, 30, 30, n: 40),
        ...solid(220, 80, 30, n: 40), // laranja: matiz colado ao vermelho
      ]);
      expect(pickPalette(close).secondary, isNull);
    });

    test('capa em preto e branco: sem cor, só o brilho médio', () {
      final gray = pickPalette(solid(200, 200, 200));
      expect(gray.primary, isNull);
      expect(gray.luma, closeTo(200 / 255, 0.01));
      expect(pickPalette(solid(10, 10, 10)).luma, lessThan(0.1));
    });

    test('tons derivados: fundo escuro e vivo, destaque claro', () {
      const red = Color(0xFFE02020);
      final back = HSLColor.fromColor(backdropTone(red));
      final bright = HSLColor.fromColor(brightTone(red));
      expect(back.lightness, closeTo(0.28, 0.01));
      expect(back.saturation, greaterThan(0.5));
      expect(bright.lightness, inInclusiveRange(0.61, 0.75));
      // Mantém o matiz da capa.
      expect(back.hue, closeTo(HSLColor.fromColor(red).hue, 3));
    });
  });

  test('versão exibida nos Ajustes bate com o pubspec.yaml', () {
    // O arquivo é lido da raiz do projeto (testes rodam nela).
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)',
      multiLine: true,
    ).firstMatch(pubspec)!;
    expect(appVersion, match.group(1));
  });
}

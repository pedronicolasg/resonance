import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/desktop_library_source.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/music_scope.dart';
import 'package:resonance/data/track.dart' show unknownAlbum, unknownArtist;
import 'package:resonance/player/media_kit_engine.dart';
import 'package:resonance/data/models.dart';

void main() {
  late Directory root;
  late Directory support;

  setUp(() {
    root = Directory.systemTemp.createTempSync('resonance_music');
    support = Directory.systemTemp.createTempSync('resonance_support');
  });

  tearDown(() {
    root.deleteSync(recursive: true);
    support.deleteSync(recursive: true);
  });

  File touch(String rel, [List<int> bytes = const [0, 1, 2, 3]]) {
    final f = File('${root.path}/$rel')..createSync(recursive: true);
    f.writeAsBytesSync(bytes);
    return f;
  }

  group('pasta Music do usuário', () {
    test('RESONANCE_MUSIC_DIR sobrepõe o caminho padrão', () {
      final dir = resolveMusicDirectory(
        environment: {'RESONANCE_MUSIC_DIR': r'D:\Meus sons'},
      );
      expect(dir.path, r'D:\Meus sons');
    });

    test('padrão do sistema termina em Music dentro da pasta do usuário', () {
      final dir = resolveMusicDirectory(
        environment: {'USERPROFILE': r'C:\Users\ana', 'HOME': '/home/ana'},
      );
      expect(dir.path.replaceAll('\\', '/'), endsWith('/Music'));
      expect(dir.path, contains('ana'));
    });
  });

  group('varredura', () {
    test(
      'lista só arquivos de áudio, em subpastas, com caminho relativo ao Music',
      () async {
        touch('a.mp3');
        touch('Rock/b.FLAC');
        touch('Rock/Ao Vivo/c.m4a');
        touch('capa.jpg');
        touch('notas.txt');
        final source = DesktopLibrarySource(
          musicDir: root,
          supportDir: support,
        );
        addTearDown(source.dispose);
        final raw = await source.queryMusic();
        final paths = {
          for (final m in raw) '${m['relativePath']}${m['displayName']}',
        };
        expect(paths, {
          'Music/a.mp3',
          'Music/Rock/b.FLAC',
          'Music/Rock/Ao Vivo/c.m4a',
        });
      },
    );

    test('o repositório aceita file:// e descarta o resto', () async {
      touch('Jazz/um.ogg');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      final repo = LibraryRepository(source, uriValidator: isFileUri);
      final tracks = await repo.load();
      expect(tracks, hasLength(1));
      final t = tracks.single;
      expect(t.uri, startsWith('file:///'));
      expect(t.relativePath, 'Music/Jazz/');
      expect(t.key, 'Music/Jazz/um.ogg');
      // Sem tags legíveis: o título vem do nome do arquivo.
      expect(t.title, 'um');
      expect(t.artist, unknownArtist);
      expect(t.album, unknownAlbum);
      // O validador padrão (MediaStore) recusa file://.
      expect(await LibraryRepository(source).load(), isEmpty);
    });

    test('ids são estáveis entre varreduras e únicos por arquivo', () async {
      touch('x.mp3');
      touch('y.mp3');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      final a = await source.queryMusic();
      final b = await source.queryMusic();
      expect({for (final m in a) m['id']}, {for (final m in b) m['id']});
      expect({for (final m in a) m['id']}.length, 2);
      expect(stableId('Music/x.mp3'), stableId('Music/x.mp3'));
      expect(stableId('Music/x.mp3'), isNot(stableId('Music/y.mp3')));
    });

    test('segunda varredura reaproveita o cache e percebe arquivos novos e removidos', () async {
      final first = touch('um.mp3');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      expect(await source.queryMusic(), hasLength(1));
      expect(File('${support.path}/library_cache.json').existsSync(), isTrue);
      touch('dois.mp3');
      expect(await source.queryMusic(), hasLength(2));
      first.deleteSync();
      expect(await source.queryMusic(), hasLength(1));
    });

    test('cache corrompido é ignorado', () async {
      touch('um.mp3');
      File('${support.path}/library_cache.json')
          .writeAsStringSync('{ isso não é json');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      expect(await source.queryMusic(), hasLength(1));
    });

    test('pasta inexistente vira biblioteca vazia, sem erro', () async {
      final source = DesktopLibrarySource(
        musicDir: Directory('${root.path}/nao-existe'),
        supportDir: support,
      );
      addTearDown(source.dispose);
      expect(await source.queryMusic(), isEmpty);
      expect(await source.hasPermission(), isTrue);
    });

    test('o texto da pasta mostrado ao usuário acompanha a pasta usada', () {
      DesktopLibrarySource(musicDir: root, supportDir: support);
      expect(musicDisplayPath, root.path);
    });
  });

  group('capas', () {
    test(
      'usa cover.jpg da pasta quando o arquivo não tem capa embutida',
      () async {
        touch('Album/faixa.mp3');
        touch('Album/Cover.JPG', [1, 2, 3, 4, 5]);
        final source = DesktopLibrarySource(
          musicDir: root,
          supportDir: support,
        );
        addTearDown(source.dispose);
        final raw = await source.queryMusic();
        final path = await source.artworkPath(raw.single['id'] as int);
        expect(path, isNotNull);
        expect(File(path!).readAsBytesSync(), [1, 2, 3, 4, 5]);
        // fica em cache, fora da pasta de músicas
        expect(path, startsWith(support.path));
      },
    );

    test('sem capa nenhuma devolve null e lembra disso', () async {
      touch('faixa.mp3');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      final raw = await source.queryMusic();
      final id = raw.single['id'] as int;
      expect(await source.artworkPath(id), isNull);
      expect(await source.artworkPath(id), isNull);
      expect(await source.artworkPath(999), isNull);
    });
  });

  group('observador da pasta', () {
    test('avisa quando um arquivo de áudio aparece', () async {
      touch('a.mp3');
      final source = DesktopLibrarySource(musicDir: root, supportDir: support);
      addTearDown(source.dispose);
      final events = <String>[];
      source.eventHandler = events.add;
      await source.queryMusic();
      touch('b.mp3');
      for (var i = 0; i < 40 && events.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(events, contains('libraryChanged'));
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  group('motor mpv (sem plugin nativo)', () {
    test('URIs file: viram caminho puro para o mpv', () {
      final uri = Uri.file(
        Platform.isWindows
            ? r'C:\Música\Rock & Roll\a b.mp3'
            : '/home/x/Música/a b.mp3',
      ).toString();
      final src = mediaKitSource(uri);
      expect(src, isNot(contains('%')));
      expect(src, contains('a b.mp3'));
      expect(
        mediaKitSource('https://exemplo.com/x.mp3'),
        'https://exemplo.com/x.mp3',
      );
    });

    test('filtros: equalizador por banda e reforço de volume', () {
      expect(MediaKitEngine.filterChain(const AudioFx()), isEmpty);
      expect(
        MediaKitEngine.filterChain(
          const AudioFx(eqEnabled: true, gains: [0, 0, 0, 0, 0]),
        ),
        isEmpty,
      );
      final chain = MediaKitEngine.filterChain(
        const AudioFx(eqEnabled: true, gains: [6, 0, -3, 0, 20], loudnessDb: 4),
      );
      expect(chain, startsWith('lavfi=['));
      expect(chain, contains('equalizer=f=60:t=o:w=2:g=6.00'));
      expect(chain, contains('equalizer=f=910:t=o:w=2:g=-3.00'));
      expect(
        chain,
        contains('equalizer=f=14000:t=o:w=2:g=12.00'),
      ); // limitado a ±12 dB
      expect(chain, isNot(contains('f=230')));
      expect(chain, contains('volume=4.00dB'));
      expect(
        MediaKitEngine.filterChain(const AudioFx(loudnessDb: 3)),
        'lavfi=[volume=3.00dB]',
      );
      // equalizador desligado ignora os ganhos
      expect(
        MediaKitEngine.filterChain(const AudioFx(gains: [9, 9, 9, 9, 9])),
        isEmpty,
      );
    });
  });
}

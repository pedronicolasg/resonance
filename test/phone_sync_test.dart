import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/data/user_data.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:resonance/sync/adb.dart';
import 'package:resonance/sync/phone_sync.dart';
import 'package:resonance/sync/sync_inbox.dart';
import 'package:resonance/sync/sync_plan.dart';
import 'package:resonance/sync/sync_protocol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

// ------------------------------------------------------------------ apoio

/// Palavras de um comando de shell com aspas simples (como `shQuote` gera).
List<String> shWords(String cmd) {
  final out = <String>[];
  final b = StringBuffer();
  var quoted = false;
  var any = false;
  for (var i = 0; i < cmd.length; i++) {
    final c = cmd[i];
    if (c == '\\' && !quoted && i + 1 < cmd.length) {
      b.write(cmd[++i]);
    } else if (c == "'") {
      quoted = !quoted;
      any = true;
    } else if (c == ' ' && !quoted) {
      if (any || b.isNotEmpty) out.add(b.toString());
      b.clear();
      any = false;
    } else {
      b.write(c);
    }
  }
  if (any || b.isNotEmpty) out.add(b.toString());
  return out;
}

/// Separa `a && b; c` em comandos simples (fora das aspas).
List<String> shCommands(String cmd) {
  final out = <String>[];
  final b = StringBuffer();
  var quoted = false;
  for (var i = 0; i < cmd.length; i++) {
    final c = cmd[i];
    if (c == "'") quoted = !quoted;
    if (!quoted && (c == ';' || (c == '&' && cmd.startsWith('&&', i)))) {
      if (c == '&') i++;
      if (b.toString().trim().isNotEmpty) out.add(b.toString().trim());
      b.clear();
    } else {
      b.write(c);
    }
  }
  if (b.toString().trim().isNotEmpty) out.add(b.toString().trim());
  return out;
}

/// Celular simulado: o armazenamento interno é uma pasta temporária e os comandos
/// de adb que a sincronização usa são interpretados aqui.
class FakePhoneAdb implements Adb {
  FakePhoneAdb(this.root);
  final Directory root;
  String state = 'device';
  bool installed = true;

  /// Chamado no `am broadcast`; devolve se o app estava aberto.
  Future<bool> Function()? onBroadcast;
  Future<void> Function()? onStart;
  final List<String> commands = [];
  final List<String> pushed = [];
  int pushes = 0;

  /// Nomes de arquivo cujo envio falha.
  final Set<String> failPush = {};

  String local(String remote) {
    if (remote.startsWith('/sdcard/')) {
      return p.joinAll([root.path, ...remote.substring(8).split('/')]);
    }
    return p.joinAll([root.path, '_tmp', ...remote.split('/')]);
  }

  @override
  Future<List<AdbDevice>> devices() async => [
    AdbDevice('ABC123', state, model: 'Moto_G'),
  ];

  @override
  Future<void> push(String serial, String localPath, String remote) async {
    if (failPush.contains(p.basename(localPath))) {
      throw AdbException('Falha ao enviar ${p.basename(localPath)}');
    }
    pushes++;
    pushed.add(remote);
    final f = File(local(remote));
    await f.parent.create(recursive: true);
    await File(localPath).copy(f.path);
  }

  @override
  Future<void> pull(String serial, String remote, String localPath) async {
    await File(local(remote)).copy(localPath);
  }

  @override
  Future<String> shell(String serial, String command) async {
    commands.add(command);
    final out = StringBuffer();
    for (final one in shCommands(command)) {
      final w = shWords(one).where((x) => !x.startsWith('2>')).toList();
      if (w.isEmpty) continue;
      switch (w.first) {
        case 'pm':
          out.write(installed ? 'package:/data/app/base.apk\n' : '');
        case 'cat':
          final f = File(local(w[1]));
          if (f.existsSync()) out.write(f.readAsStringSync());
        case 'ls':
          final d = Directory(local(w.last));
          if (d.existsSync()) {
            for (final e in d.listSync().whereType<File>()) {
              out.writeln(p.basename(e.path));
            }
          }
        case 'find':
          final path = w[1];
          if (w.contains('-delete')) {
            final dirs =
                Directory(local(path))
                    .listSync(recursive: true)
                    .whereType<Directory>()
                    .toList()
                  ..sort((a, b) => b.path.length.compareTo(a.path.length));
            for (final d in dirs) {
              if (d.listSync().isEmpty) d.deleteSync();
            }
          } else {
            final d = Directory(local(path));
            if (!d.existsSync()) continue;
            final recursive = !w.contains('-maxdepth');
            for (final e in d.listSync(recursive: recursive)) {
              if (e is! File) continue;
              final rel = p
                  .relative(e.path, from: d.path)
                  .replaceAll('\\', '/');
              out.writeln('${e.lengthSync()} $path/$rel');
            }
          }
        case 'md5sum':
          out.write(
            '${md5.convert(File(local(w[1])).readAsBytesSync())}  ${w[1]}\n',
          );
        case 'mkdir':
          Directory(local(w.last)).createSync(recursive: true);
        case 'mv':
          final to = File(local(w[3]));
          to.parent.createSync(recursive: true);
          File(local(w[2])).renameSync(to.path);
        case 'rm':
          for (final path in w.skip(2)) {
            if (w[1] == '-rf') {
              final d = Directory(local(path));
              if (d.existsSync()) d.deleteSync(recursive: true);
            }
            final f = File(local(path));
            if (f.existsSync()) f.deleteSync();
          }
        case 'true':
          break;
        case 'am':
          if (w[1] == 'broadcast') {
            final ok = await onBroadcast?.call() ?? false;
            out.write(
              'Broadcasting: Intent\nBroadcast completed: result=${ok ? 1 : 0}\n',
            );
          } else {
            await onStart?.call();
            out.write('Starting: Intent\n');
          }
        default:
          throw AdbException('comando inesperado: $command');
      }
    }
    return out.toString();
  }
}

/// Biblioteca do computador: lê de verdade uma pasta Music temporária.
class FakePcLibrary implements SyncLibrary {
  FakePcLibrary(this.music, {required this.coversDir}) {
    _load();
  }
  final Directory music;
  @override
  final String? coversDir;
  @override
  List<Track> tracks = [];
  UserData data = const UserData();
  @override
  int dataRevision = 1;
  final List<String> notices = [];

  @override
  UserData get userData => data;

  void _load() {
    var id = 1;
    tracks = [
      for (final f in music.listSync(recursive: true).whereType<File>())
        if (!p.basename(f.path).startsWith('.'))
          () {
            final rel = p
                .relative(f.path, from: music.path)
                .replaceAll('\\', '/');
            final slash = rel.lastIndexOf('/');
            return Track(
              id: id++,
              uri: Uri.file(f.path).toString(),
              displayName: p.basename(f.path),
              title: p.basenameWithoutExtension(f.path),
              artist: 'A',
              album: 'B',
              duration: Duration.zero,
              relativePath:
                  'Music/${slash < 0 ? '' : rel.substring(0, slash + 1)}',
              size: f.lengthSync(),
            );
          }(),
    ];
  }

  @override
  Future<void> importUserData(UserData d) async {
    data = d;
    dataRevision++;
  }

  @override
  Future<void> scan() async => _load();

  @override
  void notice(String message) => notices.add(message);
}

Playlist pl(String id, String name, List<String> keys) =>
    Playlist(id: id, name: name, keys: keys, createdMs: 1);

SyncFile sf(String key, int size, [String? path]) =>
    SyncFile(key: key, size: size, path: path ?? '/x/$key');

void main() {
  group('adb', () {
    test('lista aparelhos com estado e modelo', () {
      final list = parseDevices(
        'List of devices attached\n'
        'ABC123         device usb:1-1 product:x model:Moto_G device:y\n'
        'XYZ            unauthorized usb:1-2 transport_id:3\n'
        '* daemon started successfully\n',
      );
      expect(list.map((d) => d.serial), ['ABC123', 'XYZ']);
      expect(list.first.ready, isTrue);
      expect(list.first.label, 'Moto G');
      expect(list.last.state, 'unauthorized');
    });

    test('aspas do shell mantêm espaços, acentos e apóstrofos', () {
      expect(shQuote("Música d'água.mp3"), "'Música d'\\''água.mp3'");
      expect(shWords('md5sum ${shQuote("a b'c.mp3")}'), [
        'md5sum',
        "a b'c.mp3",
      ]);
    });

    test('listagem do celular vira chaves iguais às do app', () {
      final files = parsePhoneListing(
        '100 /sdcard/Music/Rock/a.mp3\r\n'
        '200 /sdcard/Music/capa.jpg\n'
        '300 /sdcard/Music/.thumbs/b.mp3\n'
        '400 /sdcard/$phoneDownloadsFolder/baixada.mp3\n'
        '500 /sdcard/$phoneDownloadsFolder/x.part\n'
        '600 /sdcard/Music/Com espaço/ção.flac\n',
      );
      expect(files.map((f) => '${f.key}=${f.size}'), [
        'Music/Rock/a.mp3=100',
        'Music/Downloads/baixada.mp3=400',
        'Music/Com espaço/ção.flac=600',
      ]);
    });
  });

  group('Espelhamento de bibliotecas', () {
    Future<String?> noHash(SyncFile f) async => null;

    Future<MirrorPlan> plan(
      List<SyncFile> source,
      List<SyncFile> dest, {
      FileHash? sourceHash,
      FileHash? destHash,
    }) => planMirror(
      source: source,
      dest: dest,
      sourceHash: sourceHash ?? noHash,
      destHash: destHash ?? noHash,
    );

    test('igual não muda; fora do lugar é movido; só na origem é copiado; '
        'só no destino é apagado', () async {
      final m = await plan(
        [
          sf('Music/Rock/a.mp3', 10), // igual
          sf('Music/Pop/B.mp3', 20), // mesmo nome e tamanho em outra pasta
          sf('Music/c.mp3', 30), // mesmo conteúdo, outro nome
          sf('Music/nova.mp3', 40), // só na origem
        ],
        [
          sf('Music/rock/A.mp3', 10), // mesmo caminho (sem maiúsculas)
          sf('Music/Antigas/b.mp3', 20),
          sf('Music/renomeada.mp3', 30),
          sf('Music/sobra.mp3', 50), // só no destino
        ],
        sourceHash: (f) async => 'h-${f.size}',
        destHash: (f) async => 'h-${f.size}',
      );
      expect(m.same, 1);
      expect(m.moves.map((e) => '${e.file.key}->${e.targetKey}'), [
        'Music/Antigas/b.mp3->Music/Pop/B.mp3',
        'Music/renomeada.mp3->Music/c.mp3',
      ]);
      expect(m.copy.map((f) => f.key), ['Music/nova.mp3']);
      expect(m.remove.map((f) => f.key), ['Music/sobra.mp3']);
      expect(m.isEmpty, isFalse);
    });

    test('mesmo tamanho com conteúdo diferente não é a mesma música', () async {
      final m = await plan(
        [sf('Music/a.mp3', 10)],
        [sf('Music/b.mp3', 10)],
        sourceHash: (f) async => 'x',
        destHash: (f) async => 'y',
      );
      expect(m.copy.map((f) => f.key), ['Music/a.mp3']);
      expect(m.remove.map((f) => f.key), ['Music/b.mp3']);
      expect(m.moves, isEmpty);
    });

    test('mesmo caminho com tamanho diferente é substituído', () async {
      final m = await plan([sf('Music/a.mp3', 11)], [sf('Music/a.mp3', 10)]);
      expect(m.copy.map((f) => f.key), ['Music/a.mp3']);
      expect(m.remove, isEmpty);
      expect(m.moves, isEmpty);
    });

    test(
      'cada arquivo do destino casa uma vez só (duplicatas são copiadas)',
      () async {
        final m = await plan(
          [sf('Music/x/a.mp3', 10), sf('Music/y/a.mp3', 10)],
          [sf('Music/z/a.mp3', 10)],
        );
        expect(m.moves, hasLength(1));
        expect(m.copy, hasLength(1));
        expect(m.remove, isEmpty);
      },
    );

    test('destino já idêntico: nada a fazer', () async {
      final m = await plan(
        [sf('Music/a.mp3', 1), sf('Music/b/c.mp3', 2)],
        [sf('Music/a.mp3', 1), sf('Music/b/c.mp3', 2)],
      );
      expect(m.isEmpty, isTrue);
      expect(m.same, 2);
    });
  });

  group('Dados trocados entre os aparelhos', () {
    final data = UserData(
      playlists: [
        pl('p1', 'Treino', ['Music/a.mp3', 'Music/b.mp3']),
      ],
      favorites: const {'Music/b.mp3', 'Music/a.mp3'},
      stats: const {'Music/a.mp3': PlayStat(plays: 3, lastMs: 99)},
      edits: const {
        'Music/a.mp3': TrackEdit(
          title: 'Editada',
          year: 2001,
          coverPath: '/pc/covers/cover_1.jpg',
        ),
      },
      lyrics: const {'Music/a.mp3': '[00:01.00]oi'},
    );

    test('ida e volta em JSON; capas viajam só pelo nome do arquivo', () {
      final json = jsonDecode(jsonEncode(userDataToJson(data)));
      expect(json['edits']['Music/a.mp3']['coverFile'], 'cover_1.jpg');
      expect(json['edits']['Music/a.mp3'].containsKey('coverPath'), isFalse);

      final back = userDataFromJson(
        (json as Map).cast<String, dynamic>(),
        coverPath: (n) => '/phone/covers/$n',
      );
      expect(back.playlists.single.keys, ['Music/a.mp3', 'Music/b.mp3']);
      expect(back.favorites, data.favorites);
      expect(back.stats['Music/a.mp3']!.plays, 3);
      expect(back.edits['Music/a.mp3']!.title, 'Editada');
      expect(back.edits['Music/a.mp3']!.coverPath, '/phone/covers/cover_1.jpg');
      expect(back.lyrics['Music/a.mp3'], '[00:01.00]oi');
    });

    test(
      'a impressão digital não depende da ordem de inserção nem do aparelho',
      () {
        final reordered = UserData(
          playlists: data.playlists,
          favorites: const {'Music/a.mp3', 'Music/b.mp3'},
          stats: data.stats,
          edits: const {
            'Music/a.mp3': TrackEdit(
              title: 'Editada',
              year: 2001,
              coverPath: '/outro/lugar/cover_1.jpg',
            ),
          },
          lyrics: data.lyrics,
        );
        expect(userDataHash(reordered), userDataHash(data));
        expect(
          userDataHash(
            UserData(
              playlists: [
                pl('p1', 'Treino', ['Music/b.mp3', 'Music/a.mp3']),
              ],
              favorites: data.favorites,
              stats: data.stats,
              edits: data.edits,
              lyrics: data.lyrics,
            ),
          ),
          isNot(userDataHash(data)),
        );
      },
    );

    test('pedidos de versões antigas são recusados', () {
      expect(PhoneState.fromJson({'format': 1, 'revision': 3}), isNull);
      expect(PhoneState.fromJson({'format': 2, 'revision': 3})!.revision, 3);
      expect(
        () => SyncIncoming.fromJson({
          'format': 1,
          'syncId': 'x',
          'kind': 'apply',
        }),
        throwsFormatException,
      );
    });
  });

  // ------------------------------------------------------ ponta a ponta

  group('Sincronização completa (celular simulado)', () {
    late Directory tmp;
    late Directory pcMusic;
    late Directory pcCovers;
    late Directory phoneRoot;
    late Directory phoneCovers;
    late FakePhoneAdb adb;
    late FakePcLibrary pc;
    late AppController phone;
    late PhoneSync sync;
    late List<String> scanned;

    File write(Directory root, String rel, String content) {
      final f = File(p.joinAll([root.path, ...rel.split('/')]));
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(content);
      return f;
    }

    String read(Directory root, String rel) =>
        File(p.joinAll([root.path, ...rel.split('/')])).readAsStringSync();

    bool exists(Directory root, String rel) =>
        File(p.joinAll([root.path, ...rel.split('/')])).existsSync();

    /// Músicas que existem de verdade no armazenamento do celular, por chave.
    Set<String> phoneMusic() {
      final out = <String>{};
      void walk(Directory d, String prefix) {
        if (!d.existsSync()) return;
        for (final e in d.listSync(recursive: true).whereType<File>()) {
          out.add(
            '$prefix${p.relative(e.path, from: d.path).replaceAll('\\', '/')}',
          );
        }
      }

      walk(Directory(p.join(phoneRoot.path, 'Music')), 'Music/');
      walk(
        Directory(
          p.joinAll([phoneRoot.path, ...phoneDownloadsFolder.split('/')]),
        ),
        'Music/Downloads/',
      );
      return out;
    }

    Set<String> pcMusicKeys() => {
      for (final f in pcMusic.listSync(recursive: true).whereType<File>())
        'Music/${p.relative(f.path, from: pcMusic.path).replaceAll('\\', '/')}',
    };

    Future<AppController> openPhone() async {
      final prefs = await PreferencesStore.open();
      final handler = ResonanceHandler(
        engine: FakeEngine(),
        artwork: NoArtwork(),
        persistence: prefs,
      );
      addTearDown(handler.dispose);
      final source = FakeLibrarySource(raw: []);
      final app = AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: await openTestDb(),
        handler: handler,
        artwork: NoArtwork(),
        coversDir: phoneCovers.path,
        syncInbox: SyncInbox(
          p.joinAll([phoneRoot.path, ...phoneSyncFolder.split('/')]),
          scanFiles: (paths) async => scanned.addAll(paths),
        ),
      );
      await app.init();
      return app;
    }

    PhoneSync newSync({Duration autoMin = Duration.zero}) => PhoneSync(
      app: pc,
      musicDir: pcMusic,
      stateDir: Directory(p.join(tmp.path, 'pc', 'state')),
      adbProvider: ({required download, required onNote}) async => adb,
      pollInterval: const Duration(hours: 1),
      waitStep: const Duration(milliseconds: 5),
      stateTimeout: const Duration(milliseconds: 200),
      resultTimeout: const Duration(milliseconds: 200),
      autoMinInterval: autoMin,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tmp = await Directory.systemTemp.createTemp('resonance_sync_');
      addTearDown(() => tmp.delete(recursive: true));
      pcMusic = Directory(p.join(tmp.path, 'pc', 'Music'))
        ..createSync(recursive: true);
      pcCovers = Directory(p.join(tmp.path, 'pc', 'covers'))
        ..createSync(recursive: true);
      phoneRoot = Directory(p.join(tmp.path, 'phone'))..createSync();
      phoneCovers = Directory(p.join(tmp.path, 'phone_private', 'covers'));
      scanned = [];

      write(pcMusic, 'Rock/nova.mp3', 'NOVA-MUSICA');
      write(pcMusic, 'Pop/igual.mp3', 'IGUAL');
      write(pcMusic, 'Rock/conteudo.mp3', 'MESMO-CONTEUDO');
      write(phoneRoot, 'Music/Antigas/igual.mp3', 'IGUAL');
      write(phoneRoot, 'Music/outro nome.mp3', 'MESMO-CONTEUDO');
      write(phoneRoot, 'Music/só no celular.mp3', 'SO-CELULAR');
      write(phoneRoot, '$phoneDownloadsFolder/baixada.mp3', 'BAIXADA');

      final cover = write(pcCovers, 'cover_pc.jpg', 'JPEG-DO-PC');
      pc = FakePcLibrary(pcMusic, coversDir: pcCovers.path)
        ..data = UserData(
          playlists: [
            pl('pc-treino', 'Treino', [
              'Music/Rock/nova.mp3',
              'Music/Pop/igual.mp3',
              'Music/Rock/conteudo.mp3',
            ]),
          ],
          favorites: const {'Music/Pop/igual.mp3'},
          stats: const {'Music/Rock/nova.mp3': PlayStat(plays: 7, lastMs: 700)},
          edits: {
            'Music/Rock/nova.mp3': TrackEdit(
              title: 'Nova (editada)',
              album: 'Disco do PC',
              coverPath: cover.path,
            ),
          },
          lyrics: const {'Music/Pop/igual.mp3': '[00:01.00]letra do pc'},
        );

      phone = await openPhone();
      await phone.createPlaylist(
        'Do celular',
        keys: ['Music/só no celular.mp3'],
      );
      await phone.toggleFavorite(makeTrack(1));
      await phone.setLyrics('Music/só no celular.mp3', 'letra do celular');
      write(phoneCovers, 'cover_ph.jpg', 'JPEG-DO-CELULAR');
      await phone.saveEdit(
        'Music/só no celular.mp3',
        TrackEdit(
          title: 'Do celular',
          coverPath: p.join(phoneCovers.path, 'cover_ph.jpg'),
        ),
      );
      scanned.clear();

      adb = FakePhoneAdb(phoneRoot)
        ..onBroadcast = () async {
          await phone.importSync();
          return true;
        };
      sync = newSync();
      addTearDown(sync.dispose);
    });

    test('computador → celular: o celular fica idêntico ao computador', () async {
      SyncPlan? asked;
      final report = await sync.syncNow(
        confirm: (plan) async {
          asked = plan;
          return true;
        },
      );
      expect(sync.error, isNull);

      // O usuário foi avisado do que seria apagado antes de qualquer mudança.
      expect(asked!.direction, SyncDirection.pcToPhone);
      expect(asked!.removals, 2);
      expect(asked!.copies, 1);
      expect(asked!.moves, 2);
      expect(asked!.destructive, isTrue);

      // Músicas: o celular tem exatamente as do computador.
      expect(phoneMusic(), {
        'Music/Rock/nova.mp3',
        'Music/Pop/igual.mp3',
        'Music/Rock/conteudo.mp3',
      });
      expect(read(phoneRoot, 'Music/Rock/nova.mp3'), 'NOVA-MUSICA');
      expect(read(phoneRoot, 'Music/Pop/igual.mp3'), 'IGUAL');
      expect(read(phoneRoot, 'Music/Rock/conteudo.mp3'), 'MESMO-CONTEUDO');
      // O que já era igual foi só movido: o único arquivo de música enviado foi o novo.
      expect(adb.pushed.where((r) => r.endsWith('upload.part')), hasLength(1));
      expect(
        Directory(p.join(phoneRoot.path, 'Music', 'Antigas')).existsSync(),
        isFalse,
      );
      expect(report!.copied, 1);
      expect(report.moved, 2);
      expect(report.removed, 2);
      expect(report.dataSynced, isTrue);

      // O sistema do celular foi avisado do que chegou e do que saiu.
      expect(
        scanned,
        containsAll([
          'Music/Rock/nova.mp3',
          'Music/Pop/igual.mp3',
          'Music/Rock/conteudo.mp3',
          'Music/Antigas/igual.mp3',
          'Music/outro nome.mp3',
          'Music/só no celular.mp3',
        ]),
      );

      // Dados: o que era do celular foi substituído pelo que é do computador.
      expect(phone.playlists.map((p) => p.name), ['Treino']);
      expect(phone.playlists.single.keys, [
        'Music/Rock/nova.mp3',
        'Music/Pop/igual.mp3',
        'Music/Rock/conteudo.mp3',
      ]);
      expect(phone.favorites, {'Music/Pop/igual.mp3'});
      expect(phone.stats['Music/Rock/nova.mp3']!.plays, 7);
      expect(phone.lyricsText('Music/Pop/igual.mp3'), '[00:01.00]letra do pc');
      expect(phone.lyricsText('Music/só no celular.mp3'), isNull);
      expect(phone.edits.keys, ['Music/Rock/nova.mp3']);
      final edit = phone.edits['Music/Rock/nova.mp3']!;
      expect(edit.title, 'Nova (editada)');
      expect(edit.album, 'Disco do PC');
      // A capa personalizada foi para a pasta de capas do celular...
      expect(edit.coverPath, p.join(phoneCovers.path, 'cover_pc.jpg'));
      expect(File(edit.coverPath!).readAsStringSync(), 'JPEG-DO-PC');
      // ...e a capa antiga do celular, que nenhuma edição usa mais, foi embora.
      expect(
        File(p.join(phoneCovers.path, 'cover_ph.jpg')).existsSync(),
        isFalse,
      );

      // De novo: nada a fazer, nada enviado, o app do celular nem é acordado.
      final pushesBefore = adb.pushes;
      adb.commands.clear();
      final again = await sync.syncNow(confirm: (_) async => true);
      expect(again!.changedSomething, isFalse);
      expect(again.summary, 'Tudo em dia com Moto G.');
      expect(adb.pushes, pushesBefore);
      expect(adb.commands.any((c) => c.startsWith('am ')), isFalse);
    });

    test('recusar a confirmação não muda nada', () async {
      final before = phoneMusic();
      final r = await sync.syncNow(confirm: (_) async => false);
      expect(r, isNull);
      expect(sync.error, 'Sincronização cancelada.');
      expect(phoneMusic(), before);
      expect(phone.playlists.map((p) => p.name), ['Do celular']);
      expect(adb.pushes, 0);
    });

    test('mudar só os dados no computador reenvia só os dados', () async {
      await sync.syncNow();
      final musicPushes = adb.pushed
          .where((r) => r.endsWith('upload.part'))
          .length;

      pc.data = UserData(
        playlists: [
          ...pc.data.playlists,
          pl('novo', 'Noite', ['Music/Rock/nova.mp3']),
        ],
        favorites: pc.data.favorites,
        stats: pc.data.stats,
        edits: pc.data.edits,
        lyrics: pc.data.lyrics,
      );
      pc.dataRevision++;
      final r = await sync.syncNow();
      expect(r!.dataSynced, isTrue);
      expect(r.copied, 0);
      expect(
        adb.pushed.where((r) => r.endsWith('upload.part')).length,
        musicPushes,
      );
      expect(phone.playlists.map((p) => p.name), ['Treino', 'Noite']);
    });

    test(
      'celular → computador: o computador fica idêntico ao celular',
      () async {
        await sync.setDirection(SyncDirection.phoneToPc);
        SyncPlan? asked;
        final report = await sync.syncNow(
          confirm: (plan) async {
            asked = plan;
            return true;
          },
        );
        expect(sync.error, isNull);
        expect(asked!.direction, SyncDirection.phoneToPc);
        expect(asked!.removals, 1); // Rock/nova.mp3 não existe no celular
        expect(asked!.copies, 2); // "só no celular" e a baixada
        expect(asked!.moves, 2);

        expect(pcMusicKeys(), {
          'Music/Antigas/igual.mp3',
          'Music/outro nome.mp3',
          'Music/só no celular.mp3',
          'Music/Downloads/baixada.mp3',
        });
        expect(read(pcMusic, 'Antigas/igual.mp3'), 'IGUAL');
        expect(read(pcMusic, 'outro nome.mp3'), 'MESMO-CONTEUDO');
        expect(read(pcMusic, 'só no celular.mp3'), 'SO-CELULAR');
        expect(read(pcMusic, 'Downloads/baixada.mp3'), 'BAIXADA');
        expect(exists(pcMusic, 'Pop/igual.mp3'), isFalse);
        expect(Directory(p.join(pcMusic.path, 'Pop')).existsSync(), isFalse);
        // O celular não foi tocado.
        expect(phoneMusic(), hasLength(4));
        expect(report!.copied, 2);
        expect(report.moved, 2);
        expect(report.removed, 1);
        expect(report.dataSynced, isTrue);

        // Dados do computador = dados do celular, com a capa trazida para a pasta de capas.
        expect(pc.data.playlists.map((p) => p.name), ['Do celular']);
        expect(pc.data.favorites, {makeTrack(1).key});
        expect(pc.data.lyrics, {'Music/só no celular.mp3': 'letra do celular'});
        final edit = pc.data.edits['Music/só no celular.mp3']!;
        expect(edit.title, 'Do celular');
        expect(edit.coverPath, p.join(pcCovers.path, 'cover_ph.jpg'));
        expect(File(edit.coverPath!).readAsStringSync(), 'JPEG-DO-CELULAR');
        // Sem sobras na pasta de troca do celular.
        final syncDir = p.joinAll([
          phoneRoot.path,
          ...phoneSyncFolder.split('/'),
        ]);
        expect(File(p.join(syncDir, exportFile)).existsSync(), isFalse);
        expect(Directory(p.join(syncDir, coversFolder)).existsSync(), isFalse);

        // De novo: nada a fazer.
        adb.commands.clear();
        final again = await sync.syncNow(confirm: (_) async => true);
        expect(again!.changedSomething, isFalse);
        expect(adb.commands.any((c) => c.startsWith('am ')), isFalse);
      },
    );

    test('envio com falha: nada é apagado do celular', () async {
      adb.failPush.add('nova.mp3');
      final r = await sync.syncNow();
      expect(r!.failed, 1);
      expect(r.removalsSkipped, isTrue);
      expect(r.summary, contains('Nada foi apagado'));
      // A música que só existia lá continua lá.
      expect(exists(phoneRoot, 'Music/só no celular.mp3'), isTrue);

      // Resolvido o problema, a próxima sincronização termina o serviço.
      adb.failPush.clear();
      final again = await sync.syncNow();
      expect(again!.failed, 0);
      expect(exists(phoneRoot, 'Music/só no celular.mp3'), isFalse);
      expect(exists(phoneRoot, 'Music/Rock/nova.mp3'), isTrue);
    });

    test('biblioteca de origem vazia não apaga o destino', () async {
      for (final f in pcMusic.listSync(recursive: true).whereType<File>()) {
        f.deleteSync();
      }
      final before = phoneMusic();
      final r = await sync.syncNow();
      expect(r, isNull);
      expect(sync.error, contains('vazia'));
      expect(phoneMusic(), before);
    });

    test('app do celular fechado: o restante entra quando ele abrir', () async {
      adb.onBroadcast = () async => false; // app fechado
      adb.onStart =
          () async {}; // o sistema abre, mas o app não responde a tempo
      final r = await sync.syncNow();
      expect(r!.pending, isTrue);
      expect(r.summary, contains('quando você abrir o Resonance'));
      // As músicas já foram espelhadas; os dados ainda não.
      expect(exists(phoneRoot, 'Music/só no celular.mp3'), isFalse);
      expect(phone.playlists.map((p) => p.name), ['Do celular']);

      // O usuário abre o app: o pedido é aplicado.
      await phone.importSync();
      expect(phone.playlists.map((p) => p.name), ['Treino']);
      final result = jsonDecode(
        File(
          p.joinAll([
            phoneRoot.path,
            ...phoneSyncFolder.split('/'),
            resultFile,
          ]),
        ).readAsStringSync(),
      );
      expect(result['status'], SyncResult.applied);

      // A próxima sincronização converge.
      adb.onBroadcast = () async {
        await phone.importSync();
        return true;
      };
      final again = await sync.syncNow();
      expect(again!.pending, isFalse);
      expect(again.copied, 0);
    });

    test(
      'o app do celular recusa o pedido: o erro chega ao computador',
      () async {
        adb.onBroadcast = () async {
          // O armazenamento do app falha na hora de aplicar: o app responde com erro.
          await phone.data.close();
          await phone.importSync();
          return true;
        };
        final r = await sync.syncNow();
        expect(r, isNull);
        expect(sync.error, contains('recusou'));
      },
    );

    test('app do celular de versão antiga pede atualização', () async {
      final dir = p.joinAll([phoneRoot.path, ...phoneSyncFolder.split('/')]);
      File(p.join(dir, phoneStateFile)).writeAsStringSync(
        jsonEncode({'format': 1, 'revision': 3, 'playlists': []}),
      );
      expect(await sync.syncNow(), isNull);
      expect(sync.error, contains('desatualizado'));
    });

    test('sem aparelho, sem autorização ou sem o app', () async {
      adb.state = 'unauthorized';
      expect(await sync.syncNow(), isNull);
      expect(sync.link, PhoneLink.unauthorized);
      expect(sync.error, contains('Aceite'));

      adb
        ..state = 'device'
        ..installed = false;
      expect(await sync.syncNow(), isNull);
      expect(sync.link, PhoneLink.notInstalled);
    });

    test('o sentido escolhido fica guardado', () async {
      await sync.setDirection(SyncDirection.phoneToPc);
      final again = newSync();
      addTearDown(again.dispose);
      await again.start();
      expect(again.direction, SyncDirection.phoneToPc);
      expect(again.autoSync, isFalse);
    });

    test('automática: sincroniza ao conectar e quando algo muda', () async {
      await sync.setAutoSync(true);
      // Ligar já faz a primeira verificação: o celular conectado é sincronizado.
      for (var i = 0; i < 400 && sync.lastReport == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      while (sync.syncing) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(sync.lastReport?.copied, 1);
      expect(phoneMusic(), hasLength(3));

      // Nova música no computador com o celular conectado.
      write(pcMusic, 'Rock/mais uma.mp3', 'MAIS-UMA');
      await pc.scan();
      await sync.tick(); // percebe a mudança
      expect(sync.lastReport?.copied, 1);
      await sync.tick(); // mudança estável: sincroniza
      expect(sync.lastReport?.copied, 1);
      expect(exists(phoneRoot, 'Music/Rock/mais uma.mp3'), isTrue);
      expect(phoneMusic(), hasLength(4));

      // Música apagada no computador: some do celular, sem perguntar.
      File(p.join(pcMusic.path, 'Rock', 'mais uma.mp3')).deleteSync();
      await pc.scan();
      await sync.tick();
      await sync.tick();
      expect(exists(phoneRoot, 'Music/Rock/mais uma.mp3'), isFalse);
      expect(sync.lastReport?.removed, 1);
    });
  });
}

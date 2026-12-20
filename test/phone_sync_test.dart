import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/data/track.dart';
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
  int pushes = 0;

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
    pushes++;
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
    if (command.startsWith('pm path')) {
      return installed ? 'package:/data/app/base.apk\n' : '';
    }
    if (command.startsWith('cat ')) {
      final f = File(local(shWords(command)[1]));
      return f.existsSync() ? f.readAsStringSync() : '';
    }
    if (command.startsWith('find ')) {
      final out = StringBuffer();
      void list(String remote, {required bool recursive}) {
        final d = Directory(local(remote));
        if (!d.existsSync()) return;
        for (final e in d.listSync(recursive: recursive)) {
          if (e is! File) continue;
          final rel = p.relative(e.path, from: d.path).replaceAll('\\', '/');
          out.writeln('${e.lengthSync()} $remote/$rel');
        }
      }

      list('/sdcard/Music', recursive: true);
      list('/sdcard/$phoneDownloadsFolder', recursive: false);
      return out.toString();
    }
    if (command.startsWith('md5sum ')) {
      final path = shWords(command)[1];
      final bytes = File(local(path)).readAsBytesSync();
      return '${md5.convert(bytes)}  $path\n';
    }
    if (command.startsWith('mkdir -p ')) {
      final w = shWords(command); // mkdir -p D && mv -f A B
      Directory(local(w[2])).createSync(recursive: true);
      File(local(w[6])).renameSync(local(w[7]));
      return '';
    }
    if (command.startsWith('rm -f ')) {
      final f = File(local(shWords(command)[2]));
      if (f.existsSync()) f.deleteSync();
      return '';
    }
    if (command.startsWith('am broadcast')) {
      final ok = await onBroadcast?.call() ?? false;
      return 'Broadcasting: Intent\nBroadcast completed: result=${ok ? 1 : 0}\n';
    }
    if (command.startsWith('am start')) {
      await onStart?.call();
      return 'Starting: Intent\n';
    }
    throw AdbException('comando inesperado: $command');
  }
}

/// Biblioteca do computador: lê de verdade uma pasta Music temporária.
class FakePcLibrary implements SyncLibrary {
  FakePcLibrary(this.music) {
    _load();
  }
  final Directory music;
  @override
  List<Track> tracks = [];
  @override
  List<Playlist> playlists = [];
  final List<String> notices = [];

  void _load() {
    var id = 1;
    tracks = [
      for (final f in music.listSync(recursive: true).whereType<File>())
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
  Future<void> replacePlaylists(List<Playlist> list) async =>
      playlists = List.of(list);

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

  group('Bibliotecas sem duplicar', () {
    Future<String?> noHash(SyncFile f) async => null;

    test('mesmo caminho, mesmo nome e tamanho, ou mesmo conteúdo', () async {
      final m = await matchLibraries(
        pc: [
          sf('Music/Rock/a.mp3', 10),
          sf('Music/Pop/B.mp3', 20),
          sf('Music/c.mp3', 30),
          sf('Music/nova.mp3', 40),
        ],
        phone: [
          sf('Music/rock/A.mp3', 11), // mesmo caminho (sem maiúsculas)
          sf('Music/Antigas/b.mp3', 20), // mesmo nome e tamanho
          sf('Music/renomeada.mp3', 30), // mesmo conteúdo
          sf('Music/outra.mp3', 40), // mesmo tamanho, conteúdo diferente
        ],
        pcHash: (f) async => f.key.contains('c.mp3') ? 'h-c' : 'h-${f.key}',
        phoneHash: (f) async =>
            f.key.contains('renomeada') ? 'h-c' : 'h-${f.key}',
      );
      expect(m.pcToPhone, {
        'Music/Rock/a.mp3': 'Music/rock/A.mp3',
        'Music/Pop/B.mp3': 'Music/Antigas/b.mp3',
        'Music/c.mp3': 'Music/renomeada.mp3',
        'Music/nova.mp3': 'Music/nova.mp3',
      });
      expect(m.toPush.map((c) => c.targetKey), ['Music/nova.mp3']);
      expect(m.toPull, isEmpty);
    });

    test('só traz do celular o que o computador não tem', () async {
      final m = await matchLibraries(
        pc: [sf('Music/a.mp3', 10)],
        phone: [
          sf('Music/a.mp3', 10),
          sf('Music/Copia/a.mp3', 10), // cópia extra: não vem
          sf('Music/Downloads/so-no-celular.mp3', 50),
        ],
        pcHash: noHash,
        phoneHash: noHash,
        pull: true,
      );
      expect(m.toPull.map((c) => c.targetKey), [
        'Music/Downloads/so-no-celular.mp3',
      ]);
      expect(m.phoneToPc['Music/Copia/a.mp3'], 'Music/a.mp3');
      expect(m.toPush, isEmpty);
    });
  });

  group('Junção de playlists', () {
    PlaylistMerge merge({
      required List<Playlist> pc,
      required List<Playlist> phone,
      SyncBase base = const SyncBase(),
      Map<String, String> pcToPhone = const {},
      Set<String> onPhone = const {},
      Set<String> onPc = const {},
    }) {
      final back = {for (final e in pcToPhone.entries) e.value: e.key};
      return mergePlaylists(
        pc: pc,
        phone: phone,
        base: base,
        toCanonical: (k) => pcToPhone[k] ?? k,
        toPc: (k) => back[k] ?? (onPc.contains(k) ? k : null),
        phoneHas: (k) => onPhone.contains(k) || back.containsKey(k),
      );
    }

    test('primeira vez: junta pelo nome e soma as faixas', () {
      final r = merge(
        pc: [
          pl('pc1', 'Treino', ['Music/a.mp3', 'Music/b.mp3']),
        ],
        phone: [
          pl('ph1', 'treino', ['Music/b.mp3', 'Music/c.mp3']),
          pl('ph2', 'Só no celular', ['Music/c.mp3']),
        ],
        pcToPhone: {'Music/a.mp3': 'Music/a.mp3', 'Music/b.mp3': 'Music/b.mp3'},
        onPhone: {'Music/c.mp3'},
      );
      expect(r.phone.map((p) => '${p.id}:${p.name}:${p.keys}'), [
        'pc1:Treino:[Music/a.mp3, Music/b.mp3, Music/c.mp3]',
        'ph2:Só no celular:[Music/c.mp3]',
      ]);
      // c.mp3 não existe no computador: não entra nas playlists dele.
      expect(r.pc.map((p) => '${p.id}:${p.keys}'), [
        'pc1:[Music/a.mp3, Music/b.mp3]',
        'ph2:[]',
      ]);
    });

    test('remoções e exclusões feitas de um lado valem para o outro', () {
      final base = SyncBase(
        pc: {
          'L': const PlaylistSnap('Lista', ['a', 'b', 'c']),
          'X': const PlaylistSnap('Apagar', ['a']),
        },
        phone: {
          'L': const PlaylistSnap('Lista', ['a', 'b', 'c']),
          'X': const PlaylistSnap('Apagar', ['a']),
        },
      );
      final r = merge(
        // no computador: tirou b, acrescentou d
        pc: [
          pl('L', 'Lista', ['a', 'c', 'd']),
          pl('X', 'Apagar', ['a']),
        ],
        // no celular: tirou c, apagou a playlist X, acrescentou e
        phone: [
          pl('L', 'Lista', ['a', 'b', 'e']),
        ],
        base: base,
        pcToPhone: {'a': 'a', 'b': 'b', 'c': 'c', 'd': 'd'},
        onPhone: {'e'},
      );
      expect(r.phone.single.keys, ['a', 'e', 'd']);
      expect(r.pc.single.keys, ['a', 'd']);
      expect(r.pc.any((p) => p.id == 'X'), isFalse);
    });

    test('playlist apagada de um lado mas alterada do outro é mantida', () {
      const snap = PlaylistSnap('Lista', ['a']);
      final r = merge(
        pc: [],
        phone: [
          pl('L', 'Lista', ['a', 'b']),
        ],
        base: const SyncBase(pc: {'L': snap}, phone: {'L': snap}),
        pcToPhone: {'a': 'a', 'b': 'b'},
      );
      expect(r.pc.single.keys, ['a', 'b']);
    });

    test('renomear no celular renomeia no computador', () {
      const snap = PlaylistSnap('Antigo', ['a']);
      final r = merge(
        pc: [
          pl('L', 'Antigo', ['a']),
        ],
        phone: [
          pl('L', 'Novo', ['a']),
        ],
        base: const SyncBase(pc: {'L': snap}, phone: {'L': snap}),
        pcToPhone: {'a': 'a'},
      );
      expect(r.pc.single.name, 'Novo');
      expect(r.pcChanged, 1);
      expect(r.phoneChanged, 0);
    });

    test('reordenar no celular mantém a ordem nova', () {
      const snap = PlaylistSnap('L', ['a', 'b', 'c']);
      expect(
        mergeKeys(
          pc: ['a', 'b', 'c'],
          phone: ['c', 'a', 'b'],
          basePc: snap.keys,
          basePhone: snap.keys,
        ),
        ['c', 'a', 'b'],
      );
    });

    test('celular mudou no meio do caminho: só acrescenta', () {
      final out = addOnlyMerge(
        [
          pl('1', 'Treino', ['a']),
        ],
        [
          pl('9', 'treino', ['b']),
          pl('2', 'Nova', ['c']),
        ],
      );
      expect(out.map((p) => '${p.id}:${p.keys}'), ['1:[a, b]', '2:[c]']);
    });
  });

  // ------------------------------------------------------ ponta a ponta

  group('Sincronização completa (celular simulado)', () {
    late Directory tmp;
    late Directory pcMusic;
    late Directory phoneRoot;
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
        handler: handler,
        artwork: NoArtwork(),
        syncInbox: SyncInbox(
          p.joinAll([phoneRoot.path, ...phoneSyncFolder.split('/')]),
          scanFiles: (paths) async => scanned.addAll(paths),
        ),
      );
      await app.init();
      return app;
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tmp = await Directory.systemTemp.createTemp('resonance_sync_');
      addTearDown(() => tmp.delete(recursive: true));
      pcMusic = Directory(p.join(tmp.path, 'pc', 'Music'))
        ..createSync(recursive: true);
      phoneRoot = Directory(p.join(tmp.path, 'phone'))..createSync();
      scanned = [];

      write(pcMusic, 'Rock/nova.mp3', 'NOVA-MUSICA');
      write(pcMusic, 'Pop/igual.mp3', 'IGUAL');
      write(pcMusic, 'Rock/conteudo.mp3', 'MESMO-CONTEUDO');
      write(phoneRoot, 'Music/Antigas/igual.mp3', 'IGUAL');
      write(phoneRoot, 'Music/outro nome.mp3', 'MESMO-CONTEUDO');
      write(phoneRoot, 'Music/só no celular.mp3', 'SO-CELULAR');
      write(phoneRoot, '$phoneDownloadsFolder/baixada.mp3', 'BAIXADA');

      pc = FakePcLibrary(pcMusic)
        ..playlists = [
          pl('pc-treino', 'Treino', [
            'Music/Rock/nova.mp3',
            'Music/Pop/igual.mp3',
            'Music/Rock/conteudo.mp3',
          ]),
        ];

      phone = await openPhone();
      await phone.createPlaylist('treino', keys: ['Music/só no celular.mp3']);
      await phone.createPlaylist(
        'Do celular',
        keys: ['Music/Downloads/baixada.mp3'],
      );

      adb = FakePhoneAdb(phoneRoot)
        ..onBroadcast = () async {
          await phone.importSync();
          return true;
        };
      sync = PhoneSync(
        app: pc,
        musicDir: pcMusic,
        stateDir: Directory(p.join(tmp.path, 'pc', 'state')),
        adbProvider: ({required download, required onNote}) async => adb,
        pollInterval: const Duration(hours: 1),
        waitStep: const Duration(milliseconds: 5),
        stateTimeout: const Duration(milliseconds: 200),
        resultTimeout: const Duration(milliseconds: 200),
      );
      addTearDown(sync.dispose);
    });

    test('envia só o que falta e junta as playlists nos dois lados', () async {
      final report = await sync.syncNow();
      expect(sync.error, isNull);
      expect(report!.pushed, 1);
      expect(report.alreadyThere, 2);
      expect(report.pending, isFalse);

      // Só a música nova foi para o celular; nada de cópias das que ele já tinha.
      expect(
        File(p.join(phoneRoot.path, 'Music', 'Rock', 'nova.mp3'))
            .readAsStringSync(),
        'NOVA-MUSICA',
      );
      expect(
        File(p.join(phoneRoot.path, 'Music', 'Pop', 'igual.mp3')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(phoneRoot.path, 'Music', 'Rock', 'conteudo.mp3'))
            .existsSync(),
        isFalse,
      );
      expect(scanned, ['Music/Rock/nova.mp3']);

      // Celular: "treino" virou a mesma playlist do computador, com as faixas dos dois.
      final treino = phone.playlistById('pc-treino')!;
      expect(treino.keys, [
        'Music/Rock/nova.mp3',
        'Music/Antigas/igual.mp3',
        'Music/outro nome.mp3',
        'Music/só no celular.mp3',
      ]);
      expect(phone.playlists.map((p) => p.name), ['Treino', 'Do celular']);

      // Computador: a playlist do celular chegou; a música que só está lá, não.
      expect(pc.playlists.map((p) => p.name), ['Treino', 'Do celular']);
      expect(pc.playlists.first.keys, [
        'Music/Rock/nova.mp3',
        'Music/Pop/igual.mp3',
        'Music/Rock/conteudo.mp3',
      ]);

      // De novo: nada a fazer, nada enviado, o app do celular nem é acordado.
      final pushesBefore = adb.pushes;
      adb.commands.clear();
      final again = await sync.syncNow();
      expect(again!.changedSomething, isFalse);
      expect(again.summary, 'Tudo em dia com Moto G.');
      expect(adb.pushes, pushesBefore);
      expect(adb.commands.any((c) => c.startsWith('am ')), isFalse);
    });

    test('remover de um lado remove do outro na próxima vez', () async {
      await sync.syncNow();
      // No computador, tira uma faixa da Treino.
      pc.playlists = [
        pc.playlists.first.copyWith(
          keys: ['Music/Rock/nova.mp3', 'Music/Rock/conteudo.mp3'],
        ),
        ...pc.playlists.skip(1),
      ];
      // No celular, apaga "Do celular".
      final doCelular = phone.playlists.firstWhere(
        (p) => p.name == 'Do celular',
      );
      await phone.deletePlaylist(doCelular.id);

      final r = await sync.syncNow();
      expect(sync.error, isNull);
      expect(r!.pushed, 0);
      expect(phone.playlistById('pc-treino')!.keys, [
        'Music/Rock/nova.mp3',
        'Music/outro nome.mp3',
        'Music/só no celular.mp3',
      ]);
      expect(pc.playlists.map((p) => p.name), ['Treino']);
    });

    test('trazer do celular copia o que só está lá, sem duplicar', () async {
      await sync.setPullFromPhone(true);
      final r = await sync.syncNow();
      expect(sync.error, isNull);
      expect(r!.pulled, 2);
      expect(
        File(p.join(pcMusic.path, 'só no celular.mp3')).readAsStringSync(),
        'SO-CELULAR',
      );
      expect(
        File(p.join(pcMusic.path, 'Downloads', 'baixada.mp3'))
            .readAsStringSync(),
        'BAIXADA',
      );
      // As que já existem com outro nome não vêm de novo.
      expect(
        File(p.join(pcMusic.path, 'outro nome.mp3')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(pcMusic.path, 'Antigas', 'igual.mp3')).existsSync(),
        isFalse,
      );
      await pc.scan();
      expect(pc.playlists.first.keys.last, 'Music/só no celular.mp3');
      expect(pc.playlists.firstWhere((p) => p.name == 'Do celular').keys, [
        'Music/Downloads/baixada.mp3',
      ]);
    });

    test(
      'app do celular fechado: playlists ficam para quando ele abrir',
      () async {
        adb.onBroadcast = () async => false; // app fechado
        adb.onStart =
            () async {}; // o sistema abre, mas o app não responde a tempo
        final r = await sync.syncNow();
        expect(r!.pending, isTrue);
        expect(r.summary, contains('quando você abrir o Resonance'));
        expect(phone.playlistById('pc-treino'), isNull);

        // O usuário abre o app: o pedido é aplicado.
        await phone.importSync();
        expect(phone.playlistById('pc-treino'), isNotNull);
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

        // A próxima sincronização converge sem enviar nada.
        adb.onBroadcast = () async {
          await phone.importSync();
          return true;
        };
        final again = await sync.syncNow();
        expect(again!.pushed, 0);
        expect(again.pending, isFalse);
      },
    );

    test('celular mudou depois da leitura: o pedido só acrescenta', () async {
      adb.onBroadcast = () async {
        // Usuário cria uma playlist no celular bem nessa hora.
        await phone.createPlaylist('Agora', keys: ['Music/outro nome.mp3']);
        await phone.importSync();
        return true;
      };
      await sync.syncNow();
      expect(phone.playlists.map((p) => p.name), [
        'treino',
        'Do celular',
        'Agora',
      ]);
      expect(phone.playlists.first.keys, [
        'Music/só no celular.mp3',
        'Music/Rock/nova.mp3',
        'Music/Antigas/igual.mp3',
        'Music/outro nome.mp3',
      ]);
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

    test('automática: sincroniza ao conectar e quando algo muda', () async {
      await sync.setAutoSync(true);
      // Ligar já faz a primeira verificação: o celular conectado é sincronizado.
      for (var i = 0; i < 400 && sync.lastReport == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      while (sync.syncing) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(sync.lastReport?.pushed, 1);

      // Nova música no computador com o celular conectado.
      write(pcMusic, 'Rock/mais uma.mp3', 'MAIS-UMA');
      await pc.scan();
      await sync.tick(); // percebe a mudança
      expect(sync.lastReport?.pushed, 1);
      await sync.tick(); // mudança estável: sincroniza
      expect(sync.lastReport?.pushed, 1);
      expect(
        File(p.join(phoneRoot.path, 'Music', 'Rock', 'mais uma.mp3'))
            .existsSync(),
        isTrue,
      );
    });
  });
}

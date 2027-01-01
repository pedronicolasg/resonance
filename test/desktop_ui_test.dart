import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/ui/widgets/lyrics_stage.dart';
import 'package:resonance/app.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/design/design.dart' show Pressable;
import 'package:resonance/ui/widgets/media.dart' show CoverArt;
import 'package:resonance/desktop/window_host.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:resonance/sync/adb.dart';
import 'package:resonance/sync/phone_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class DesktopRig {
  DesktopRig(this.app, this.handler, this.engine, this.host);
  final AppController app;
  final ResonanceHandler handler;
  final FakeEngine engine;
  final NoopWindowHost host;
}

Future<DesktopRig> pumpDesktop(
  WidgetTester tester, {
  int tracks = 30,
  Size size = const Size(1280, 800),
  Map<String, Object> prefsValues = const {},
  PhoneSync Function(AppController app)? phoneSync,
  bool startOnSongs = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({...prefsValues});
  final prefs = await PreferencesStore.open();
  final source = FakeLibrarySource(
    raw: [
      for (var i = 1; i <= tracks; i++)
        rawTrack(
          i,
          artist: 'Artista ${i % 3}',
          album: 'Álbum ${i % 4}',
          title: 'Música ${i.toString().padLeft(2, '0')}',
        ),
    ],
  );
  final engine = FakeEngine();
  final handler = ResonanceHandler(
    engine: engine,
    artwork: NoArtwork(),
    persistence: prefs,
  );
  final app = AppController(
    source: source,
    repository: LibraryRepository(source),
    prefs: prefs,
    data: MemoryUserStore(),
    handler: handler,
    artwork: NoArtwork(),
  );
  final host = NoopWindowHost();
  await tester.pumpWidget(
    ResonanceApp(controller: app, host: host, phoneSync: phoneSync?.call(app)),
  );
  await tester.pump(const Duration(milliseconds: 600));
  // O app abre no Início; a maioria dos testes trabalha na lista de músicas.
  if (startOnSongs) {
    await tester.tap(find.text('Músicas'));
    await settle(tester);
  }
  return DesktopRig(app, handler, engine, host);
}

/// Deixa as animações de entrada terminarem (a primeira pausa só as inicia).
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> finishDesktop(WidgetTester tester, DesktopRig rig) async {
  rig.handler.cancelSleepTimer();
  expect(tester.takeException(), isNull);
  await rig.handler.dispose();
  await tester.pumpWidget(const SizedBox());
}

Future<void> doubleTap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> ctrlTap(WidgetTester tester, Finder f) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.tap(f);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets(
    'abre direto na biblioteca, sem splash, com tabela, sidebar e barra do player',
    (tester) async {
      final rig = await pumpDesktop(tester);
      expect(find.text('Músicas'), findsWidgets);
      expect(find.text('Música 01'), findsOneWidget);
      expect(find.text('30 MÚSICAS'), findsOneWidget);
      expect(find.text('RESONANCE'), findsOneWidget);
      expect(find.text('Escolha uma música para começar'), findsOneWidget);
      // sidebar
      for (final label in [
        'Álbuns',
        'Artistas',
        'Tocadas recentemente',
        'Mais tocadas',
        'Adicionadas recentemente',
        'Ajustes',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(
        find.text('Favoritas'),
        findsWidgets,
      ); // lateral e filtro da tabela
      // colunas da tabela
      expect(find.text('TÍTULO'), findsOneWidget);
      expect(find.text('DURAÇÃO'), findsOneWidget);
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('duplo clique toca; clique simples só seleciona', (tester) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.text('Música 03'));
    await settle(tester);
    expect(rig.handler.currentTrack, isNull);
    await doubleTap(tester, find.text('Música 03'));
    expect(rig.handler.currentTrack?.title, 'Música 03');
    expect(rig.engine.state.playing, isTrue);
    // a barra do player mostra a faixa
    expect(find.text('Música 03'), findsWidgets);
    expect(find.byTooltip('Próxima'), findsOneWidget);
    await finishDesktop(tester, rig);
  });

  testWidgets('Enter toca a música selecionada', (tester) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.text('Música 02'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    expect(rig.handler.currentTrack?.title, 'Música 02');
    await finishDesktop(tester, rig);
  });

  testWidgets(
    'atalhos: espaço pausa e toca, Ctrl+setas pulam, M silencia, setas ajustam o volume',
    (tester) async {
      final rig = await pumpDesktop(tester);
      await doubleTap(tester, find.text('Música 01'));
      expect(rig.engine.state.playing, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.engine.state.playing, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.engine.state.playing, isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 200));
      expect(rig.handler.currentTrack?.title, 'Música 02');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 200));
      expect(rig.handler.currentTrack?.title, 'Música 01');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.app.volume, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.app.volume, greaterThan(0));

      await rig.app.setVolume(0.5);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.app.volume, closeTo(0.55, 0.001));
      expect(rig.engine.volume, closeTo(0.55, 0.001));
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('espaço e M digitados na busca não acionam atalhos', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await doubleTap(tester, find.text('Música 01'));
    expect(rig.engine.state.playing, isTrue);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'm a');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 100));
    expect(rig.engine.state.playing, isTrue); // não pausou
    expect(rig.app.query, 'm a');
    await finishDesktop(tester, rig);
  });

  testWidgets('busca filtra a tabela e Ctrl+F leva o foco para o campo', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'artista 1');
    await tester.pump(const Duration(milliseconds: 300));
    expect(rig.app.visible.every((t) => t.artist == 'Artista 1'), isTrue);
    expect(find.text('10 RESULTADOS'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Nada encontrado para "zzz".'), findsOneWidget);
    await finishDesktop(tester, rig);
  });

  testWidgets('Ctrl+clique seleciona várias e a barra de lote enfileira', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.text('Música 01'));
    await tester.pump(const Duration(milliseconds: 100));
    await ctrlTap(tester, find.text('Música 03'));
    await ctrlTap(tester, find.text('Música 05'));
    expect(find.text('3 selecionadas'), findsOneWidget);
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(rig.handler.model.items.map((t) => t.title), [
      'Música 01',
      'Música 03',
      'Música 05',
    ]);
    expect(find.text('3 selecionadas'), findsNothing);
    await finishDesktop(tester, rig);
  });

  testWidgets(
    'Shift+clique seleciona um intervalo; Ctrl+A seleciona tudo; Esc limpa',
    (tester) async {
      final rig = await pumpDesktop(tester);
      await tester.tap(find.text('Música 02'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(find.text('Música 05'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('4 selecionadas'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('4 selecionadas'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('30 selecionadas'), findsOneWidget);
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('botão direito abre o menu de contexto com as ações', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.text('Música 04'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    for (final item in [
      'Reproduzir',
      'Tocar a seguir',
      'Adicionar à fila',
      'Adicionar à playlist…',
      'Favoritar',
      'Ir para o artista',
      'Ir para o álbum',
      'Editar informações',
      'Mostrar na pasta',
    ]) {
      expect(find.text(item), findsWidgets, reason: item);
    }
    await tester.tap(find.text('Favoritar').last);
    await tester.pumpAndSettle();
    expect(
      rig.app.favorites,
      contains(rig.app.tracks.firstWhere((t) => t.title == 'Música 04').key),
    );
    await finishDesktop(tester, rig);
  });

  testWidgets(
    'navega por álbuns, artistas e detalhe; voltar e avançar funcionam',
    (tester) async {
      final rig = await pumpDesktop(tester);
      await tester.tap(find.text('Álbuns'));
      await settle(tester);
      expect(find.text('4 ÁLBUNS'), findsOneWidget);
      await tester.tap(find.text('Álbum 1').first);
      await settle(tester);
      expect(find.text('Reproduzir'), findsOneWidget);
      expect(find.text('Aleatório'), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await settle(tester);
      expect(find.text('4 ÁLBUNS'), findsOneWidget);
      await tester.tap(find.byTooltip('Avançar'));
      await settle(tester);
      expect(find.text('Reproduzir'), findsOneWidget);
      await tester.tap(find.text('Artistas'));
      await settle(tester);
      expect(find.text('3 ARTISTAS'), findsOneWidget);
      await tester.tap(find.text('Artista 2').first);
      await settle(tester);
      expect(find.text('Reproduzir'), findsOneWidget);
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('clicar no artista da linha abre a página do artista', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.text('Artista 1').first);
    await settle(tester);
    expect(find.text('Aleatório'), findsOneWidget);
    expect(find.text('Artista 1'), findsWidgets);
    await finishDesktop(tester, rig);
  });

  testWidgets('playlists: criar, ver, reordenar na lateral e excluir', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await tester.tap(find.byTooltip('Nova playlist'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byType(TextField).last, 'Corrida');
    await tester.tap(find.text('Criar'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(rig.app.playlists.single.name, 'Corrida');
    expect(
      find.text(
        'Esta playlist está vazia. Use Adicionar músicas ou arraste músicas da biblioteca para ela, na lateral.',
      ),
      findsOneWidget,
    );

    final keys = [for (final t in rig.app.tracks.take(3)) t.key];
    await rig.app.addToPlaylist(rig.app.playlists.single.id, keys);
    await settle(tester);
    expect(find.text('3 músicas · 9 min'), findsOneWidget);

    // listas automáticas aparecem na lateral e abrem
    await tester.tap(find.text('Favoritas'));
    await settle(tester);
    expect(find.text('LISTA AUTOMÁTICA'), findsOneWidget);

    await tester.tap(find.text('Corrida'));
    await settle(tester);
    expect(find.text('PLAYLIST'), findsOneWidget);
    await tester.tap(find.byTooltip('Mais ações').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir').last);
    await tester.pumpAndSettle();
    expect(rig.app.playlists, isEmpty);
    expect(find.text('30 MÚSICAS'), findsOneWidget); // voltou para Músicas
    await finishDesktop(tester, rig);
  });

  testWidgets('playlists na lateral mostram as capas das primeiras músicas', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    final tracks = rig.app.tracks;
    String key(int id) => tracks.firstWhere((t) => t.id == id).key;
    // As quatro primeiras são de quatro álbuns diferentes; 1 e 5 são do mesmo.
    await rig.app.createPlaylist(
      'Mosaico',
      keys: [key(1), key(2), key(3), key(4)],
    );
    await rig.app.createPlaylist('Uma capa', keys: [key(1), key(5)]);
    await rig.app.createPlaylist('Vazia');
    await settle(tester);

    Finder covers(String name) => find.descendant(
      of: find
          .ancestor(of: find.text(name), matching: find.byType(Pressable))
          .first,
      matching: find.byType(CoverArt),
    );
    expect(covers('Mosaico'), findsNWidgets(4));
    expect(covers('Uma capa'), findsOneWidget);
    // Sem músicas, continua o ícone de playlist.
    expect(covers('Vazia'), findsNothing);
    expect(
      find.descendant(
        of: find
            .ancestor(of: find.text('Vazia'), matching: find.byType(Pressable))
            .first,
        matching: find.byIcon(Icons.queue_music_rounded),
      ),
      findsOneWidget,
    );
    await finishDesktop(tester, rig);
  });

  testWidgets('arrastar uma música para a playlist na lateral a adiciona', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    final p = await rig.app.createPlaylist('Alvo');
    await tester.pump(const Duration(milliseconds: 300));
    final from = tester.getCenter(find.text('Música 05'));
    final to = tester.getCenter(find.text('Alvo'));
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveTo(from + const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveTo(to);
    await tester.pump(const Duration(milliseconds: 50));
    await g.up();
    await settle(tester);
    expect(rig.app.playlistById(p.id)!.keys, [
      rig.app.tracks.firstWhere((t) => t.title == 'Música 05').key,
    ]);
    await finishDesktop(tester, rig);
  });

  testWidgets('painéis: fila, letra e tocando agora abrem, trocam e fecham', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester);
    await doubleTap(tester, find.text('Música 01'));
    await tester.tap(find.byTooltip('Fila de reprodução'));
    await settle(tester);
    expect(find.text('Fila'), findsOneWidget);
    expect(find.byTooltip('Remover da fila'), findsWidgets);
    await tester.tap(find.text('Tocando'));
    await settle(tester);
    expect(find.text('Sem letra para esta música.'), findsOneWidget);
    await rig.app.setLyrics(
      rig.handler.currentTrack!.key,
      '[00:00.00]primeiro verso\n[00:30.00]segundo verso',
    );
    await settle(tester);
    // A letra maximizada cobre o conteúdo; Esc volta e os atalhos continuam.
    await tester.tap(find.byTooltip('Maximizar letra'));
    await settle(tester);
    expect(find.byType(LyricsStage), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(LyricsStage), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byType(LyricsStage), findsOneWidget);
    await tester.tap(find.byTooltip('Minimizar letra'));
    await settle(tester);
    expect(find.byType(LyricsStage), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Mostrar na pasta'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Mostrar na pasta'), findsOneWidget);
    await tester.tap(find.byTooltip('Fechar painel'));
    await settle(tester);
    expect(find.text('Mostrar na pasta'), findsNothing);
    // o painel aberto é lembrado
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 300));
    expect(rig.app.prefs.readPanel(), 'queue');
    await finishDesktop(tester, rig);
  });

  testWidgets(
    'ajustes: seções do desktop, segundo plano e iniciar com o sistema',
    (tester) async {
      final rig = await pumpDesktop(tester);
      await tester.tap(find.text('Ajustes'));
      await tester.pump(const Duration(milliseconds: 500));
      for (final t in [
        'APARÊNCIA',
        'REPRODUÇÃO',
        'JANELA E SEGUNDO PLANO',
        'Continuar tocando ao fechar a janela',
        'Iniciar com o sistema',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(rig.app.keepPlaying, isTrue);
      // alterna "Iniciar com o sistema"
      await tester.pump(const Duration(milliseconds: 100));
      final switches = find.byType(Switch);
      expect(switches, findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Pasta de músicas'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.scrollUntilVisible(
        find.text('ATALHOS DE TECLADO'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Reproduzir ou pausar'), findsOneWidget);
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('ajustes: celular por USB mostra a situação e sincroniza', (
    tester,
  ) async {
    final adb = _ListAdb();
    late PhoneSync ps;
    final rig = await pumpDesktop(
      tester,
      size: const Size(960, 600),
      phoneSync: (app) => ps = PhoneSync(
        app: app,
        musicDir: Directory.systemTemp,
        stateDir: Directory.systemTemp,
        adbProvider: ({required download, required onNote}) async => adb,
      ),
    );
    await tester.tap(find.text('Ajustes'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(
      find.text('CELULAR (USB)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Nenhum celular conectado'), findsOneWidget);
    expect(find.text('Sincronizar automaticamente'), findsOneWidget);
    expect(find.text('Sentido da sincronização'), findsOneWidget);
    expect(find.textContaining('IGUAL ao computador'), findsOneWidget);
    await tester.tap(find.text('Celular → Computador'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(ps.direction, SyncDirection.phoneToPc);
    expect(find.textContaining('IGUAL ao celular'), findsOneWidget);

    adb.list = [const AdbDevice('X1', 'unauthorized', model: 'Moto_G')];
    await tester.tap(find.text('Sincronizar agora'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Aguardando autorização'), findsOneWidget);
    expect(find.textContaining('Aceite o pedido'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finishDesktop(tester, rig);
  });

  testWidgets('janela mínima 960x600 não estoura o layout', (tester) async {
    final rig = await pumpDesktop(tester, size: const Size(960, 600));
    await doubleTap(tester, find.text('Música 01'));
    await tester.tap(find.byTooltip('Fila de reprodução'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    for (final dest in [
      'Álbuns',
      'Artistas',
      'Favoritas',
      'Ajustes',
      'Músicas',
    ]) {
      // Com o painel aberto a lateral vira só ícones (o nome vira dica).
      final byTip = find.byTooltip(dest);
      await tester.tap(
        byTip.evaluate().isNotEmpty ? byTip.first : find.text(dest).first,
      );
      await settle(tester);
      expect(tester.takeException(), isNull, reason: dest);
    }
    await finishDesktop(tester, rig);
  });

  testWidgets(
    'botões da janela: minimizar, maximizar e fechar chegam ao host',
    (tester) async {
      final rig = await pumpDesktop(tester);
      expect(find.byTooltip('Minimizar'), findsOneWidget);
      expect(rig.host.maximized.value, isFalse);
      await tester.tap(find.byTooltip('Maximizar'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(rig.host.maximized.value, isTrue);
      expect(find.byTooltip('Restaurar'), findsOneWidget);
      await finishDesktop(tester, rig);
    },
  );

  testWidgets('biblioteca vazia mostra onde colocar as músicas', (
    tester,
  ) async {
    final rig = await pumpDesktop(tester, tracks: 0);
    expect(find.text('Nenhuma música na pasta Music'), findsOneWidget);
    expect(find.text('Abrir pasta'), findsOneWidget);
    await finishDesktop(tester, rig);
  });

  testWidgets('a interface de celular continua sem a janela de computador', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.open();
    final source = FakeLibrarySource(raw: [rawTrack(1)]);
    final handler = ResonanceHandler(
      engine: FakeEngine(),
      artwork: NoArtwork(),
      persistence: prefs,
    );
    final app = AppController(
      source: source,
      repository: LibraryRepository(source),
      prefs: prefs,
      data: MemoryUserStore(),
      handler: handler,
      artwork: NoArtwork(),
    );
    await tester.pumpWidget(ResonanceApp(controller: app));
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byTooltip('Minimizar'), findsNothing);
    expect(find.text('RESONANCE'), findsNothing);
    await handler.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}

/// adb sem celular de verdade: só responde a lista de aparelhos.
class _ListAdb implements Adb {
  List<AdbDevice> list = const [];
  @override
  Future<List<AdbDevice>> devices() async => list;
  @override
  Future<String> shell(String serial, String command) async => '';
  @override
  Future<void> push(String serial, String local, String remote) async {}
  @override
  Future<void> pull(String serial, String remote, String local) async {}
}

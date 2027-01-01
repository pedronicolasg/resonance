import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/ui/widgets/lyrics_stage.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/app.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:resonance/ui/screens/collection_screen.dart';
import 'package:resonance/ui/screens/edit_track_screen.dart';
import 'package:resonance/ui/screens/equalizer_screen.dart';
import 'package:resonance/ui/screens/now_playing_screen.dart';
import 'package:resonance/ui/shell/nav_widgets.dart' show AppNavRail;
import 'package:resonance/ui/widgets/audio_bars.dart';
import 'package:resonance/ui/widgets/cards.dart' show ArtistRow;
import 'package:resonance/ui/widgets/mini_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class Rig {
  Rig(this.app, this.handler, this.source, this.engine);
  final AppController app;
  final ResonanceHandler handler;
  final FakeLibrarySource source;
  final FakeEngine engine;
}

Future<Rig> pumpApp(
  WidgetTester tester, {
  int tracks = 12,
  Size size = const Size(1080, 2340),
  Map<String, Object> prefsValues = const {},
  bool openLibrary = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({...prefsValues});
  final prefs = await PreferencesStore.open();
  final source = FakeLibrarySource(
    raw: [for (var i = 1; i <= tracks; i++) rawTrack(i)],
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
  await tester.pumpWidget(ResonanceApp(controller: app));
  await tester.pump(const Duration(milliseconds: 2400));
  await tester.pump(const Duration(milliseconds: 600));
  // O app abre no Início; a maioria dos testes usa a lista da Biblioteca.
  if (openLibrary) {
    await tester.tap(find.text('Biblioteca'));
    await settle(tester);
  }
  return Rig(app, handler, source, engine);
}

Future<void> finish(WidgetTester tester, Rig rig) async {
  rig.handler.cancelSleepTimer();
  expect(tester.takeException(), isNull);
  await rig.handler.dispose();
  await tester.pumpWidget(const SizedBox());
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Voltar'));
  await settle(tester);
}

Future<void> openPlayer(WidgetTester tester, Rig rig) async {
  await tester.tap(find.text('Faixa 1'));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.byType(MiniPlayer));
  await settle(tester);
  expect(find.byType(NowPlayingScreen), findsOneWidget);
}

Finder inPlayer(Finder f) =>
    find.descendant(of: find.byType(NowPlayingScreen), matching: f);

void main() {
  testWidgets(
    'seleção múltipla: segurar, marcar, enfileirar em lote e sair com o voltar',
    (tester) async {
      final rig = await pumpApp(tester);

      await tester.longPress(find.text('Faixa 1'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 selecionada'), findsOneWidget);

      await tester.tap(find.text('Faixa 10'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('2 selecionadas'), findsOneWidget);

      await tester.tap(find.byTooltip('Mais ações'));
      await settle(tester);
      await tester.tap(find.text('Adicionar à fila'));
      await settle(tester);
      expect(rig.handler.model.items.map((t) => t.title), [
        'Faixa 1',
        'Faixa 10',
      ]);
      expect(find.textContaining('selecionada'), findsNothing);

      // Voltar do sistema fecha a seleção em vez de sair da tela.
      await tester.longPress(find.text('Faixa 11'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 selecionada'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('selecionada'), findsNothing);

      await finish(tester, rig);
    },
  );

  testWidgets('selecionar todas e adicionar à playlist em lote', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    final p = await rig.app.createPlaylist('Lote');

    await tester.longPress(find.text('Faixa 1'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Selecionar todas'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('12 selecionadas'), findsOneWidget);

    await tester.tap(find.byTooltip('Adicionar à playlist'));
    await settle(tester);
    await tester.tap(find.text('Lote'));
    await settle(tester);
    expect(rig.app.playlistById(p.id)!.keys.length, 12);
    expect(find.textContaining('selecionada'), findsNothing);

    await finish(tester, rig);
  });

  testWidgets('Tocando agora: letra, timer de sono, velocidade e equalizador', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    await openPlayer(tester, rig);

    // Barras animadas ficam visíveis enquanto toca.
    expect(find.byType(AudioBars), findsOneWidget);

    // Letra: sem letra → adicionar → o trecho aparece junto da capa
    expect(find.text('Sem letra para esta música.'), findsOneWidget);
    await tester.tap(find.byTooltip('Adicionar letra'));
    await settle(tester);
    await tester.enterText(
      find.byType(TextField).last,
      '[00:00.50]olá mundo\n[00:30.00]segundo verso',
    );
    await tester.tap(find.text('Salvar'));
    await settle(tester);
    expect(find.text('olá mundo'), findsOneWidget);
    expect(
      rig.app.lyricsText(rig.handler.currentTrack!.key),
      contains('olá mundo'),
    );

    // Maximizada, a letra toma a tela; "voltar" só minimiza.
    await tester.tap(find.byTooltip('Maximizar letra'));
    await settle(tester);
    expect(find.byType(LyricsStage), findsOneWidget);
    expect(find.byType(AudioBars), findsNothing);
    expect(find.text('segundo verso'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.byType(LyricsStage), findsNothing);

    // Loop Bubble: ligar, mudar a transição e desligar
    await tester.tap(find.byTooltip('Loop Bubble'));
    await settle(tester);
    await tester.tap(find.text('Ativar loop'));
    await settle(tester);
    final key = rig.handler.currentTrack!.key;
    expect(rig.handler.loop.value?.key, key);
    // Ligar não salva: só vira bubble quando o usuário pede.
    expect(rig.app.bubblesOf(key), isEmpty);
    await tester.ensureVisible(find.text('Pausa'));
    await tester.tap(find.text('Pausa'));
    await settle(tester);
    expect(rig.handler.loop.value!.region.transition, LoopTransition.pause);

    await tester.ensureVisible(find.text('Salvar bubble'));
    await tester.tap(find.text('Salvar bubble'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Meu trecho');
    await tester.tap(find.text('Salvar'));
    await settle(tester);
    expect(rig.app.bubblesOf(key).single.name, 'Meu trecho');
    expect(
      rig.app.bubblesOf(key).single.region,
      rig.handler.loop.value!.region,
    );
    expect(find.text('Bubble salva'), findsOneWidget);

    await tester.ensureVisible(find.text('Desligar loop'));
    await tester.tap(find.text('Desligar loop'));
    await settle(tester);
    expect(rig.handler.loop.value, isNull);

    // Um toque na bubble salva liga o loop outra vez.
    await tester.ensureVisible(find.text('Meu trecho'));
    await tester.tap(find.text('Meu trecho'));
    await settle(tester);
    expect(
      rig.handler.loop.value?.region,
      rig.app.bubblesOf(key).single.region,
    );

    await tester.tap(find.byTooltip('Opções de Meu trecho'));
    await settle(tester);
    await tester.tap(find.text('Renomear'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Ponte');
    await tester.tap(find.text('Renomear'));
    await settle(tester);
    expect(rig.app.bubblesOf(key).single.name, 'Ponte');

    await tester.tap(find.byTooltip('Opções de Ponte'));
    await settle(tester);
    await tester.tap(find.text('Excluir'));
    await settle(tester);
    await tester.tap(find.text('Excluir').last);
    await settle(tester);
    expect(rig.app.bubblesOf(key), isEmpty);
    expect(find.text('Ponte'), findsNothing);
    await tester.tapAt(const Offset(10, 10)); // fecha a sheet
    await settle(tester);

    // Timer de sono
    await tester.tap(inPlayer(find.byTooltip('Mais ações')));
    await settle(tester);
    await tester.tap(find.text('Timer de sono'));
    await settle(tester);
    await tester.tap(find.text('15 minutos'));
    await settle(tester);
    expect(rig.handler.sleep.value.active, isTrue);
    expect(find.byTooltip('Timer de sono'), findsOneWidget);

    // Velocidade
    await tester.tap(inPlayer(find.byTooltip('Mais ações')));
    await settle(tester);
    await tester.tap(find.text('Velocidade'));
    await settle(tester);
    await tester.tap(find.text('1.5×'));
    await settle(tester);
    expect(rig.engine.speed, 1.5);
    await tester.tapAt(const Offset(10, 10)); // fecha a sheet
    await settle(tester);
    expect(find.byTooltip('Velocidade'), findsOneWidget);

    // Equalizador
    await tester.tap(inPlayer(find.byTooltip('Mais ações')));
    await settle(tester);
    await tester.tap(find.text('Equalizador'));
    await settle(tester);
    expect(find.byType(EqualizerScreen), findsOneWidget);
    await tester.tap(find.text('Rock'));
    await settle(tester);
    expect(rig.app.fx.preset, 'rock');
    expect(rig.engine.lastFx!.gains.length, 5); // o fake expõe 5 bandas
    await tester.tap(find.text('Ativar equalizador'));
    await settle(tester);
    expect(rig.app.fx.eqEnabled, isTrue);

    await finish(tester, rig);
  });

  testWidgets('tocar no artista abre a tela do artista com suas músicas', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    await openPlayer(tester, rig);

    await tester.tap(inPlayer(find.text('Artista')));
    await settle(tester);
    expect(find.byType(CollectionScreen), findsOneWidget);
    expect(find.text('12 músicas · 36 min'), findsOneWidget);
    expect(find.text('Reproduzir'), findsWidgets);

    await finish(tester, rig);
  });

  testWidgets('Tocando agora em paisagem usa duas colunas sem estourar', (
    tester,
  ) async {
    final rig = await pumpApp(tester, size: const Size(2400, 1080));
    expect(
      find.byType(AppNavRail),
      findsOneWidget,
    ); // navegação lateral no modo largo

    await tester.tap(find.text('Faixa 1'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(MiniPlayer));
    await settle(tester);
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.byTooltip('Próxima'), findsWidgets);

    await finish(tester, rig);
  });

  testWidgets(
    'Biblioteca: abas de álbuns e artistas abrem as telas de detalhe',
    (tester) async {
      final rig = await pumpApp(tester);

      await tester.tap(find.text('Álbuns'));
      await settle(tester);
      expect(find.text('Álbum'), findsOneWidget);
      await tester.tap(find.text('Álbum'));
      await settle(tester);
      expect(find.byType(CollectionScreen), findsOneWidget);
      await tester.tap(find.text('Reproduzir'));
      await settle(tester);
      expect(rig.handler.model.length, 12);
      await back(tester);

      await tester.tap(find.text('Artistas'));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(ArtistRow),
          matching: find.text('Artista'),
        ),
        findsOneWidget,
      );

      await finish(tester, rig);
    },
  );

  testWidgets(
    'Biblioteca com muitas músicas mostra o índice A–Z e pula para a letra',
    (tester) async {
      final rig = await pumpApp(tester, tracks: 0);
      rig.source.raw = [
        for (var i = 0; i < 40; i++)
          rawTrack(
            i + 1,
            title: '${String.fromCharCode(65 + (i % 8))} música ${i + 100}',
          ),
      ];
      await rig.app.scan();
      await settle(tester);

      expect(find.text('H'), findsOneWidget); // letra no índice lateral
      final before = find.text('A música 100');
      expect(before, findsOneWidget);
      await tester.tap(find.text('H'));
      await settle(tester);
      expect(find.textContaining('H música'), findsWidgets);

      await finish(tester, rig);
    },
  );

  testWidgets('Playlists: listas automáticas e faixa indisponível', (
    tester,
  ) async {
    final rig = await pumpApp(tester);
    final p = await rig.app.createPlaylist(
      'Mix',
      keys: ['Music/faixa1.mp3', 'Music/sumiu.mp3'],
    );
    await tester.tap(find.text('Playlists'));
    await settle(tester);
    for (final t in [
      'Favoritas',
      'Tocadas recentemente',
      'Mais tocadas',
      'Adicionadas recentemente',
      'Mix',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }

    await tester.tap(find.text('Mais tocadas'));
    await settle(tester);
    expect(find.textContaining('Ouça algumas músicas'), findsOneWidget);
    await back(tester);

    await tester.tap(find.text('Mix'));
    await settle(tester);
    expect(find.text('1 faixa indisponível'), findsOneWidget);
    expect(find.text('sumiu'), findsOneWidget);
    await tester.tap(find.byTooltip('Remover da playlist'));
    await settle(tester);
    expect(rig.app.missingOf(rig.app.playlistById(p.id)!), isEmpty);
    expect(find.text('1 faixa indisponível'), findsNothing);

    await finish(tester, rig);
  });

  testWidgets('Ajustes: seções novas e o criador', (tester) async {
    final rig = await pumpApp(tester);
    await tester.tap(find.text('Ajustes'));
    await settle(tester);

    for (final label in [
      'Tom da capa',
      'Sem pausa entre músicas',
      'Transição suave',
      'Equalizador e volume',
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.scrollUntilVisible(
      find.text('Pedro Nícolas Gomes de Souza'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Pedro Nícolas Gomes de Souza'), findsOneWidget);

    await finish(tester, rig);
  });

  testWidgets(
    'Editar informações: salvar muda a música na biblioteca e restaurar volta ao original',
    (tester) async {
      final rig = await pumpApp(tester);

      await tester.tap(find.byTooltip('Mais ações').first);
      await settle(tester);
      await tester.tap(find.text('Editar informações'));
      await settle(tester);
      expect(find.byType(EditTrackScreen), findsOneWidget);

      final title = find.widgetWithText(TextField, 'Título');
      expect((tester.widget<TextField>(title).controller)!.text, 'Faixa 1');
      await tester.enterText(title, 'Nome novo');
      await tester.enterText(
        find.widgetWithText(TextField, 'Artista'),
        'Gente Nova',
      );
      await tester.tap(find.text('Salvar'));
      await settle(tester);

      expect(find.byType(EditTrackScreen), findsNothing);
      expect(
        rig.app.tracks.any(
          (t) => t.title == 'Nome novo' && t.artist == 'Gente Nova',
        ),
        isTrue,
      );
      expect(rig.app.artistNamed('Gente Nova'), isNotNull);

      await rig.app.resetEdit('Music/faixa1.mp3');
      await settle(tester);
      expect(
        rig.app.tracks.any(
          (t) => t.title == 'Faixa 1' && t.artist == 'Artista',
        ),
        isTrue,
      );
      expect(rig.app.artistNamed('Gente Nova'), isNull);

      await finish(tester, rig);
    },
  );

  testWidgets('Tom da capa ligado não quebra a tela Tocando agora', (
    tester,
  ) async {
    final rig = await pumpApp(
      tester,
      prefsValues: {'coverColors': true, 'visualizer': false},
    );
    expect(rig.app.coverColors, isTrue);
    await openPlayer(tester, rig);
    expect(find.byType(AudioBars), findsNothing);
    await finish(tester, rig);
  });
}

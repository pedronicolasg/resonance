import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/app.dart';
import 'package:resonance/data/library_repository.dart';
import 'package:resonance/data/preferences_store.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/state/app_controller.dart';
import 'package:resonance/ui/screens/now_playing_screen.dart';
import 'package:resonance/ui/widgets/mini_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  {
    testWidgets('UI renderiza sem erros', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      final prefs = await PreferencesStore.open();
      final source = FakeLibrarySource(
        raw: [for (var i = 1; i <= 12; i++) rawTrack(i)],
      );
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

      // Início: o player compacto já está na tela, mesmo sem nada tocando.
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.text('Nada tocando'), findsOneWidget);

      await tester.tap(find.text('Biblioteca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Faixa 1'), findsOneWidget);

      // Toca uma faixa → mini player aparece; abre o player completo.
      await tester.tap(find.text('Faixa 1'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(handler.currentTrack?.id, 1);
      await tester.tap(find.byTooltip('Próxima').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        handler.currentTrack?.id,
        10,
      ); // ordem por título: "Faixa 1", "Faixa 10"...

      await tester.tap(find.byType(MiniPlayer));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NowPlayingScreen), findsOneWidget);
      expect(find.text('Faixa 10'), findsWidgets);
      expect(find.byTooltip('Fila de reprodução'), findsOneWidget);

      await tester.tap(find.byTooltip('Fila de reprodução'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Fila de reprodução'), findsWidgets);

      expect(tester.takeException(), isNull);
      handler.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  }
}

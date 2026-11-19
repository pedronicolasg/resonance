import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/artwork_cache.dart';
import 'data/library_repository.dart';
import 'data/library_source.dart';
import 'data/preferences_store.dart';
import 'player/just_audio_engine.dart';
import 'player/resonance_handler.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  final prefs = await PreferencesStore.open();
  final source = MethodChannelLibrarySource();
  final artwork = ArtworkCache(source);

  final handler = await AudioService.init<ResonanceHandler>(
    builder: () => ResonanceHandler(
      engine: JustAudioEngine(),
      artwork: artwork,
      persistence: prefs,
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'br.resonance.resonance.playback',
      androidNotificationChannelName: 'Reprodução RESONANCE',
      androidNotificationIcon: 'mipmap/ic_launcher',
      androidStopForegroundOnPause: false,
    ),
  );

  runApp(ResonanceApp(
    controller: AppController(
      source: source,
      repository: LibraryRepository(source),
      prefs: prefs,
      handler: handler,
      artwork: artwork,
    ),
  ));
}

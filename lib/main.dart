import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory, getDatabasesPath;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import 'app.dart';
import 'core/platform.dart';
import 'data/app_database.dart';
import 'data/artwork_cache.dart';
import 'data/desktop_library_source.dart';
import 'data/library_repository.dart';
import 'data/library_source.dart';
import 'data/music_scope.dart';
import 'data/preferences_store.dart';
import 'desktop/desktop_window_host.dart';
import 'downloads/audio_extractor.dart';
import 'downloads/desktop_extractor.dart';
import 'downloads/desktop_tools.dart';
import 'downloads/download_manager.dart';
import 'player/just_audio_engine.dart';
import 'player/media_kit_engine.dart';
import 'player/player_engine.dart';
import 'player/resonance_handler.dart';
import 'state/app_controller.dart';
import 'sync/adb.dart';
import 'sync/phone_sync.dart';
import 'sync/sync_inbox.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (isDesktopPlatform) {
    await _runDesktop(args);
  } else {
    await _runMobile();
  }
}

Future<void> _runMobile() async {
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  final prefs = await PreferencesStore.open();
  final db = await AppDatabase.open(
    databaseFactory,
    p.join(await getDatabasesPath(), 'resonance.db'),
  );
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

  // Downloads ficam na pasta própria do app (não exige permissão de armazenamento).
  final external = await getExternalStorageDirectory();
  final cache = await getApplicationCacheDirectory();
  final downloads = external == null
      ? null
      : DownloadManager(
          extractor: YtDlpExtractor(),
          dir: '${external.path}/Downloads',
          coverDir: '${cache.path}/download_art',
        );

  // Sincronização com o computador por USB: troca de arquivos na pasta própria do app.
  const library = MethodChannel('br.resonance/library');
  final inbox = external == null
      ? null
      : SyncInbox(
          '${external.path}/sync',
          scanFiles: (paths) =>
              library.invokeMethod('scanFiles', {'paths': paths}),
        );

  runApp(
    ResonanceApp(
      controller: AppController(
        source: source,
        repository: LibraryRepository(source),
        prefs: prefs,
        data: db,
        handler: handler,
        artwork: artwork,
        downloads: downloads,
        syncInbox: inbox,
        coversDir: p.join(
          (await getApplicationSupportDirectory()).path,
          'covers',
        ),
      ),
    ),
  );
}

/// Windows, Linux e macOS: biblioteca na pasta Music do usuário, motor mpv, janela
/// própria, bandeja do sistema e controles de mídia do sistema (via audio_service).
Future<void> _runDesktop(List<String> args) async {
  MediaKit.ensureInitialized();
  final prefs = await PreferencesStore.open();

  // Só uma janela do RESONANCE por vez: abrir de novo mostra a que já existe.
  DesktopWindowHost? host;
  final primary = await SingleInstance.claim(() => host?.show());
  if (!primary) exit(0);
  host = await DesktopWindowHost.init(
    prefs: prefs,
    startHidden: args.contains(backgroundFlag),
  );

  final source = DesktopLibrarySource();
  final artwork = ArtworkCache(source);
  final PlayerEngine engine = MediaKitEngine();

  ResonanceHandler build() =>
      ResonanceHandler(engine: engine, artwork: artwork, persistence: prefs);
  ResonanceHandler handler;
  try {
    // Registra o player nos controles de mídia do sistema (teclas de mídia, tela de bloqueio).
    handler = await AudioService.init<ResonanceHandler>(
      builder: build,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'br.resonance.resonance.playback',
      ),
    );
  } catch (e) {
    // Sem integração com o sistema (ex.: Linux sem D-Bus): o player funciona do mesmo jeito.
    debugPrint('RESONANCE: controles de mídia do sistema indisponíveis ($e)');
    handler = build();
  }

  final support = await getApplicationSupportDirectory();
  sqfliteFfiInit();
  final db = await AppDatabase.open(
    databaseFactoryFfi,
    p.join(support.path, 'resonance.db'),
  );
  final downloads = DownloadManager(
    extractor: DesktopExtractor(DesktopTools(p.join(support.path, 'tools'))),
    dir: p.join(source.musicDir.path, 'Downloads'),
    stagingDir: p.join(support.path, 'downloads_parciais'),
    notifier: NoDownloadNotifier(),
  );

  final controller = AppController(
    downloads: downloads,
    source: source,
    repository: LibraryRepository(source, uriValidator: isFileUri),
    prefs: prefs,
    data: db,
    handler: handler,
    artwork: artwork,
    coversDir: p.join(support.path, 'covers'),
  );
  await host.attach(controller);

  // Sincronização com o celular pela depuração USB (adb).
  final tools = DesktopTools(p.join(support.path, 'tools'));
  final phoneSync = PhoneSync(
    app: controller,
    musicDir: source.musicDir,
    stateDir: Directory(p.join(support.path, 'phone_sync')),
    adbProvider: ({required download, required onNote}) async {
      final exe = download
          ? await tools.ensureAdb(onNote: onNote, cancelled: () => false)
          : tools.findAdb();
      if (exe == null) throw const AdbException('adb não encontrado.');
      return ProcessAdb(exe);
    },
  );
  unawaited(phoneSync.start());

  runApp(
    ResonanceApp(controller: controller, host: host, phoneSync: phoneSync),
  );
}

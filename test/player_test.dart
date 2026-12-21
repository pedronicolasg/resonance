import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/player/player_engine.dart';
import 'package:resonance/player/queue_model.dart';
import 'package:resonance/player/resonance_handler.dart';

import 'fakes.dart';

void main() {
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

  String? currentId() => handler.mediaItem.value?.id;

  group('Reprodução', () {
    test('tocar uma faixa carrega e inicia', () async {
      await handler.playQueue(tracks, 1);
      expect(engine.loaded.last, tracks[1].uri);
      expect(handler.playbackState.value.playing, isTrue);
      expect(currentId(), tracks[1].uri);
      expect(handler.queue.value, hasLength(4));
    });

    test('pausar e continuar', () async {
      await handler.playQueue(tracks, 0);
      await handler.pause();
      expect(handler.playbackState.value.playing, isFalse);
      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('próxima e anterior', () async {
      await handler.playQueue(tracks, 0);
      await handler.skipToNext();
      expect(currentId(), tracks[1].uri);
      await handler.skipToNext();
      expect(currentId(), tracks[2].uri);
      await handler.skipToPrevious();
      expect(currentId(), tracks[1].uri);
    });

    test(
      'anterior após 3s reinicia a faixa; no fim da fila, próxima não avança',
      () async {
        await handler.playQueue(tracks, 2);
        engine.position = const Duration(seconds: 10);
        await handler.skipToPrevious();
        expect(currentId(), tracks[2].uri);
        expect(engine.position, Duration.zero);

        await handler.playQueue(tracks, 3);
        await handler.skipToNext();
        expect(currentId(), tracks[3].uri);
      },
    );

    test('reprodução contínua: fim da faixa avança para a próxima', () async {
      await handler.playQueue(tracks, 0);
      engine.complete();
      await Future<void>.delayed(Duration.zero);
      expect(currentId(), tracks[1].uri);
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('fim da última faixa pausa e volta ao início', () async {
      await handler.playQueue(tracks, 3);
      engine.complete();
      await Future<void>.delayed(Duration.zero);
      expect(currentId(), tracks[3].uri);
      expect(handler.playbackState.value.playing, isFalse);
      expect(engine.position, Duration.zero);
    });
  });

  group('Shuffle e repeat', () {
    test('shuffle mantém a faixa atual e embaralha o restante', () async {
      final many = List.generate(30, (i) => makeTrack(i + 1));
      await handler.playQueue(many, 5);
      await handler.setShuffleMode(AudioServiceShuffleMode.all);
      final order = handler.model.items;
      expect(order.first, many[5]);
      expect(order.toSet(), many.toSet());
      expect(order, isNot(many)); // chance de falso positivo ≈ 1/29!
      expect(
        handler.playbackState.value.shuffleMode,
        AudioServiceShuffleMode.all,
      );
      expect(store.shuffle, isTrue);

      await handler.setShuffleMode(AudioServiceShuffleMode.none);
      expect(handler.model.items, many);
      expect(handler.model.current, many[5]);
    });

    test('repeat one repete a mesma faixa ao terminar', () async {
      await handler.playQueue(tracks, 1);
      await handler.setRepeatMode(AudioServiceRepeatMode.one);
      engine.complete();
      await Future<void>.delayed(Duration.zero);
      expect(currentId(), tracks[1].uri);
      expect(handler.playbackState.value.playing, isTrue);
      expect(store.repeat, RepeatMode.one);
    });

    test('repeat all volta ao início da fila', () async {
      await handler.playQueue(tracks, 3);
      await handler.setRepeatMode(AudioServiceRepeatMode.all);
      engine.complete();
      await Future<void>.delayed(Duration.zero);
      expect(currentId(), tracks[0].uri);
    });
  });

  group('Fila', () {
    test('remover e reordenar', () async {
      await handler.playQueue(tracks, 0);
      await handler.moveQueueItem(0, 2);
      expect(handler.model.items.map((t) => t.id), [2, 3, 1, 4]);
      expect(
        handler.model.current,
        tracks[0],
      ); // continua apontando para a faixa atual
      await handler.removeQueueItemAt(3);
      expect(handler.model.length, 3);
      await handler.removeQueueItemAt(2); // remove a faixa atual (id 1)
      expect(handler.model.items.any((t) => t.id == 1), isFalse);
      expect(
        currentId(),
        handler.model.current!.uri,
      ); // passou a tocar a seguinte
    });

    test('tocar a seguir / adicionar à fila', () async {
      await handler.playQueue(tracks.sublist(0, 2), 0);
      handler.playNext(tracks[3]);
      handler.enqueueTrack(tracks[2]);
      expect(handler.model.items.map((t) => t.id), [1, 4, 2, 3]);
    });
  });

  group('Arquivos inválidos', () {
    test('faixa inválida emite erro e pula para a próxima', () async {
      engine.failingUris.add(tracks[1].uri);
      final errors = <String>[];
      handler.errors.listen(errors.add);
      await handler.playQueue(tracks, 1);
      await Future<void>.delayed(Duration.zero);
      expect(errors, hasLength(1));
      expect(errors.single, contains(tracks[1].title));
      expect(currentId(), tracks[2].uri);
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('todas inválidas: não entra em loop e para', () async {
      for (final t in tracks) {
        engine.failingUris.add(t.uri);
      }
      final errors = <String>[];
      handler.errors.listen(errors.add);
      await handler.playQueue(tracks, 0);
      await Future<void>.delayed(Duration.zero);
      expect(errors.length, tracks.length);
      expect(handler.playbackState.value.playing, isFalse);
    });
  });

  group('Segundo plano', () {
    test('por padrão continua tocando ao remover dos recentes', () async {
      await handler.playQueue(tracks, 0);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('desativado: remover dos recentes para a música', () async {
      handler.keepPlayingWhenClosed = false;
      await handler.playQueue(tracks, 0);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.playing, isFalse);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });

    test('pausado e removido dos recentes sempre encerra o serviço', () async {
      await handler.playQueue(tracks, 0);
      await handler.pause();
      await handler.onTaskRemoved();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });
  });

  group('Segundo plano com download', () {
    test('com download em andamento, remover dos recentes só pausa', () async {
      handler
        ..keepPlayingWhenClosed = false
        ..keepAlive = () => true;
      await handler.playQueue(tracks, 0);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.playing, isFalse);
      // O serviço de mídia continua de pé (o motor do Flutter vive nele).
      expect(
        handler.playbackState.value.processingState,
        isNot(AudioProcessingState.idle),
      );
    });

    test('sem download, volta a encerrar o serviço', () async {
      var downloading = true;
      handler.keepAlive = () => downloading;
      await handler.playQueue(tracks, 0);
      await handler.pause();
      downloading = false;
      await handler.onTaskRemoved();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });
  });

  group('Restauração', () {
    test('restaura faixa e posição sem iniciar a reprodução', () async {
      await handler.restore(
        tracks: tracks,
        index: 2,
        position: const Duration(seconds: 42),
        shuffle: false,
        repeat: RepeatMode.all,
      );
      expect(currentId(), tracks[2].uri);
      expect(engine.position, const Duration(seconds: 42));
      expect(handler.playbackState.value.playing, isFalse);
      expect(
        handler.playbackState.value.repeatMode,
        AudioServiceRepeatMode.all,
      );
    });
  });

  test(
    'estado de EngineProcessing.idle reflete em AudioProcessingState.idle',
    () {
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
      expect(engine.state.processing, EngineProcessing.idle);
    },
  );
}

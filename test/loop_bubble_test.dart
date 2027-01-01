import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/core/lyrics.dart';
import 'package:resonance/data/models.dart';
import 'package:resonance/data/track.dart';
import 'package:resonance/data/user_data.dart';
import 'package:resonance/player/loop_bubble.dart';
import 'package:resonance/player/resonance_handler.dart';
import 'package:resonance/sync/sync_protocol.dart';

import 'fakes.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

void main() {
  group('Volume da transição', () {
    LoopRegion region(LoopTransition t) =>
        LoopRegion(start: s(10), end: s(20), transition: t, fade: s(2));

    test('seco nunca mexe no volume', () {
      expect(loopGain(region(LoopTransition.none), s(19.9), lapped: true), 1);
    });

    test('fade desce no fim e só sobe no começo depois da primeira volta', () {
      final r = region(LoopTransition.fade);
      expect(loopGain(r, s(15), lapped: true), 1);
      expect(loopGain(r, s(19), lapped: true), closeTo(0.5, 0.001));
      expect(loopGain(r, s(10), lapped: false), 1);
      expect(loopGain(r, s(11), lapped: true), closeTo(0.5, 0.001));
      // Bem antes do trecho (introdução) o som é normal.
      expect(loopGain(r, s(3), lapped: true), 1);
    });

    test('mergulho não chega ao silêncio', () {
      expect(
        loopGain(region(LoopTransition.dip), s(20), lapped: true),
        closeTo(0.25, 0.001),
      );
    });

    test('o trecho cabe na faixa e nunca fica menor que o mínimo', () {
      final fitted = LoopRegion(start: s(179), end: s(400)).fit(s(180));
      expect(fitted.start, s(178));
      expect(fitted.end, s(180));
    });
  });

  group('Refrão pela letra', () {
    test('acha o bloco repetido e devolve cada vez que é cantado', () {
      final lyrics = parseLyrics('''
[00:05.00]primeira estrofe
[00:10.00]segundo verso dela
[00:20.00]Esse é o refrão!
[00:25.00]que volta sempre
[00:30.00]outra estrofe
[00:40.00]esse é o refrão
[00:45.00]que volta sempre
[00:50.00]
[01:00.00]fim
''');
      final found = findChorus(lyrics, s(90));
      expect(found.map((b) => (b.start, b.end)), [
        (s(20), s(30)),
        (s(40), s(50)),
      ]);
    });

    test('sem repetição ou sem sincronia não sugere nada', () {
      expect(findChorus(parseLyrics('[00:01.00]a\n[00:09.00]b'), s(30)), []);
      expect(findChorus(parseLyrics('a\nb\na\nb'), s(30)), []);
    });
  });

  test('as bubbles salvas viajam na sincronização, na ordem', () {
    final data = UserData(
      bubbles: {
        'Music/a.mp3': [
          SavedBubble(
            name: 'Refrão',
            region: LoopRegion(
              start: s(1),
              end: s(9),
              transition: LoopTransition.dip,
            ),
          ),
          SavedBubble(
            name: 'Solo',
            region: LoopRegion(start: s(20), end: s(30)),
          ),
        ],
      },
    );
    final json = jsonDecode(jsonEncode(userDataToJson(data)));
    final back = userDataFromJson(json as Map<String, dynamic>);
    expect(back.bubbles, data.bubbles);
    expect(userDataToJson(const UserData()).containsKey('bubbles'), isFalse);
  });

  group('No player', () {
    late FakeEngine engine;
    late ResonanceHandler handler;
    late List<Track> tracks;

    setUp(() async {
      engine = FakeEngine();
      handler = ResonanceHandler(engine: engine, artwork: NoArtwork());
      tracks = List.generate(3, (i) => makeTrack(i + 1));
      await handler.playQueue(tracks, 0);
    });
    tearDown(() => handler.dispose());

    Future<void> at(Duration position) async {
      engine.emitPosition(position);
      await Future<void>.delayed(Duration.zero);
    }

    test('liga no começo do trecho e volta ao chegar no fim', () async {
      await handler.setLoop(LoopRegion(start: s(30), end: s(45)));
      expect(engine.position, s(30));
      expect(engine.prepared, isNull);

      await at(s(44.5));
      expect(engine.volume, closeTo(0.5, 0.001));
      await at(s(45));
      expect(engine.position, s(30));
      expect(handler.loop.value!.laps, 1);
      expect(engine.volume, 0);
      await at(s(32));
      expect(engine.volume, 1);
    });

    test('o volume escolhido vale junto com o fade', () async {
      await handler.setVolume(0.5);
      await handler.setLoop(LoopRegion(start: s(30), end: s(45)));
      await at(s(44.5));
      expect(engine.volume, closeTo(0.25, 0.001));
      expect(handler.volume, 0.5);
      handler.clearLoop();
      expect(engine.volume, 0.5);
      expect(engine.prepared, tracks[1].uri);
    });

    test('pular para depois estoura a bolha; para antes, não', () async {
      await handler.setLoop(LoopRegion(start: s(30), end: s(45)));
      await handler.seek(s(5));
      expect(handler.loop.value, isNotNull);
      await handler.seek(s(100));
      expect(handler.loop.value, isNull);
    });

    test('trocar de música desliga', () async {
      await handler.setLoop(LoopRegion(start: s(30), end: s(45)));
      await handler.skipToNext();
      expect(handler.loop.value, isNull);
      expect(handler.currentTrack, tracks[1]);
    });

    test('trecho até o fim da faixa volta em vez de avançar', () async {
      await handler.setLoop(LoopRegion(start: s(150), end: s(180)));
      engine.complete();
      await Future<void>.delayed(Duration.zero);
      expect(handler.currentTrack, tracks[0]);
      expect(engine.position, s(150));
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('a pausa respira e recomeça, sem parecer parado', () async {
      await handler.setLoop(
        LoopRegion(start: s(30), end: s(45), transition: LoopTransition.pause),
      );
      await at(s(45));
      expect(engine.state.playing, isFalse);
      expect(handler.playbackState.value.playing, isTrue);
      await Future<void>.delayed(loopRestTime + s(0.2));
      expect(engine.state.playing, isTrue);
      expect(engine.position, s(30));
    });

    test('pausar no respiro fica pausado', () async {
      await handler.setLoop(
        LoopRegion(start: s(30), end: s(45), transition: LoopTransition.pause),
      );
      await at(s(45));
      await handler.pause();
      await Future<void>.delayed(loopRestTime + s(0.2));
      expect(engine.state.playing, isFalse);
      expect(handler.playbackState.value.playing, isFalse);
      expect(engine.position, s(30));
    });
  });
}

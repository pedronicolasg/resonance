import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:resonance/player/queue_model.dart';

import 'fakes.dart';

void main() {
  final tracks = List.generate(5, (i) => makeTrack(i + 1));

  test('nextIndex/previousIndex sem repeat', () {
    final q = QueueModel()..setQueue(tracks, 0);
    expect(q.previousIndex(), isNull);
    expect(q.nextIndex(), 1);
    q.index = 4;
    expect(q.nextIndex(), isNull);
    expect(q.previousIndex(), 3);
  });

  test('repeat all dá a volta; repeat one repete só no fim natural', () {
    final q = QueueModel()..setQueue(tracks, 4);
    q.repeat = RepeatMode.all;
    expect(q.nextIndex(), 0);
    q.index = 0;
    expect(q.previousIndex(), 4);
    q.repeat = RepeatMode.one;
    expect(q.nextIndex(auto: true), 0);
    expect(q.nextIndex(), 1);
  });

  test('shuffle é determinístico com seed e preserva o conjunto', () {
    final q = QueueModel(random: Random(1))..setQueue(tracks, 2);
    q.setShuffle(true);
    expect(q.current, tracks[2]);
    expect(q.index, 0);
    expect(q.items.toSet(), tracks.toSet());
    q.setShuffle(false);
    expect(q.items, tracks);
    expect(q.current, tracks[2]);
  });

  test('remover antes da atual ajusta o índice', () {
    final q = QueueModel()..setQueue(tracks, 3);
    q.removeAt(0);
    expect(q.current, tracks[3]);
    q.removeAt(q.index); // atual → passa a apontar para a seguinte
    expect(q.current, tracks[4]);
  });
}

import 'dart:math';

import '../data/track.dart';

enum RepeatMode { off, all, one }

/// Lógica pura da fila (ordem, shuffle, repeat). Sem dependências de plataforma.
/// Com shuffle ligado, a fila mostrada JÁ está embaralhada (faixa atual primeiro).
class QueueModel {
  QueueModel({Random? random}) : _random = random ?? Random();
  final Random _random;

  List<Track> _order = [];
  List<Track> _original = [];
  int index = -1;
  bool shuffle = false;
  RepeatMode repeat = RepeatMode.off;

  List<Track> get items => List.unmodifiable(_order);
  int get length => _order.length;
  bool get isEmpty => _order.isEmpty;
  Track? get current =>
      index >= 0 && index < _order.length ? _order[index] : null;

  void setQueue(List<Track> tracks, int start) {
    _original = List.of(tracks);
    _order = List.of(tracks);
    index = tracks.isEmpty ? -1 : start.clamp(0, tracks.length - 1);
    if (shuffle) _shuffleKeepingCurrent();
  }

  /// Restaura fila salva já na ordem exibida, sem reembaralhar.
  void restoreOrder(List<Track> tracks, int start) {
    _order = List.of(tracks);
    _original = List.of(tracks);
    index = tracks.isEmpty ? -1 : start.clamp(0, tracks.length - 1);
  }

  void _shuffleKeepingCurrent() {
    if (_order.isEmpty) return;
    final cur = _order[index];
    final rest = List.of(_order)..removeAt(index);
    rest.shuffle(_random);
    _order = [cur, ...rest];
    index = 0;
  }

  void setShuffle(bool on) {
    if (on == shuffle) return;
    shuffle = on;
    if (_order.isEmpty) return;
    if (on) {
      _shuffleKeepingCurrent();
    } else {
      final cur = current;
      final present = _order.toSet();
      _order = _original.where(present.contains).toList();
      index = cur == null ? 0 : _order.indexOf(cur);
    }
  }

  /// Índice da próxima faixa, ou null se a fila terminou.
  /// [auto] = fim natural da faixa (repeat one repete a mesma).
  int? nextIndex({bool auto = false}) {
    if (_order.isEmpty) return null;
    if (auto && repeat == RepeatMode.one) return index;
    if (index + 1 < _order.length) return index + 1;
    if (repeat != RepeatMode.off) return 0;
    return null;
  }

  int? previousIndex() {
    if (_order.isEmpty) return null;
    if (index > 0) return index - 1;
    if (repeat == RepeatMode.all) return _order.length - 1;
    return null;
  }

  void removeAt(int i) {
    if (i < 0 || i >= _order.length) return;
    final removed = _order.removeAt(i);
    _original.remove(removed);
    if (i < index) {
      index--;
    } else if (index >= _order.length) {
      index = _order.length - 1;
    }
  }

  /// [newIndex] já ajustado (posição final do item).
  void move(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _order.length) return;
    newIndex = newIndex.clamp(0, _order.length - 1);
    final item = _order.removeAt(oldIndex);
    _order.insert(newIndex, item);
    if (oldIndex == index) {
      index = newIndex;
    } else if (oldIndex < index && newIndex >= index) {
      index--;
    } else if (oldIndex > index && newIndex <= index) {
      index++;
    }
    if (!shuffle) _original = List.of(_order);
  }

  /// Troca faixas pelas versões atualizadas (mesma chave), mantendo ordem e índice.
  void replaceByKey(Map<String, Track> updated) {
    _order = [for (final t in _order) updated[t.key] ?? t];
    _original = [for (final t in _original) updated[t.key] ?? t];
  }

  void insertNext(Track track) {
    if (_order.isEmpty) {
      setQueue([track], 0);
      return;
    }
    _order.insert(index + 1, track);
    if (shuffle) {
      _original.add(track);
    } else {
      _original = List.of(_order);
    }
  }

  void enqueue(Track track) {
    if (_order.isEmpty) {
      setQueue([track], 0);
      return;
    }
    _order.add(track);
    _original.add(track);
  }
}

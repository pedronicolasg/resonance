/// Letra de música: sincronizada (formato LRC) ou texto simples.
library;

import 'formatters.dart';

class LyricLine {
  const LyricLine(this.time, this.text);
  final Duration time;
  final String text;
}

class Lyrics {
  const Lyrics(this.lines, {required this.synced});
  final List<LyricLine> lines;
  final bool synced;

  bool get isEmpty => lines.isEmpty;

  /// Índice da linha ativa em [position] (-1 antes da primeira). Só faz sentido se [synced].
  int activeIndex(Duration position) {
    var lo = 0;
    var hi = lines.length - 1;
    var found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= position) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

final _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _offsetTag = RegExp(
  r'^\[offset:\s*([+-]?\d+)\s*\]$',
  caseSensitive: false,
);
final _metaTag = RegExp(r'^\[[a-zA-Z]+:.*\]$');

/// Lê LRC (várias marcas por linha, `[offset:]`) ou texto simples.
Lyrics parseLyrics(String raw) {
  final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  var offsetMs = 0;
  final timed = <LyricLine>[];
  final plain = <String>[];

  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    final off = _offsetTag.firstMatch(trimmed);
    if (off != null) {
      offsetMs = int.tryParse(off.group(1)!) ?? 0;
      continue;
    }
    final matches = <Match>[];
    var rest = trimmed;
    while (true) {
      final m = _timeTag.matchAsPrefix(rest);
      if (m == null) break;
      matches.add(m);
      rest = rest.substring(m.end);
    }
    if (matches.isEmpty) {
      // Linhas de metadados ([ar:..], [ti:..]) não entram na letra.
      if (_metaTag.hasMatch(trimmed)) continue;
      plain.add(trimmed);
      continue;
    }
    for (final m in matches) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final frac = m.group(3);
      final ms = frac == null
          ? 0
          : int.parse(frac.padRight(3, '0').substring(0, 3));
      final total = (min * 60 + sec) * 1000 + ms + offsetMs;
      timed.add(
        LyricLine(Duration(milliseconds: total < 0 ? 0 : total), rest.trim()),
      );
    }
  }

  if (timed.isNotEmpty) {
    timed.sort((a, b) => a.time.compareTo(b.time));
    return Lyrics(timed, synced: true);
  }
  // Texto simples: preserva linhas em branco (estrofes), sem vazias nas pontas.
  while (plain.isNotEmpty && plain.first.isEmpty) {
    plain.removeAt(0);
  }
  while (plain.isNotEmpty && plain.last.isEmpty) {
    plain.removeLast();
  }
  return Lyrics([
    for (final l in plain) LyricLine(Duration.zero, l),
  ], synced: false);
}

/// Um trecho da letra que se repete na música (em geral, o refrão).
class LyricBlock {
  const LyricBlock(this.start, this.end);
  final Duration start;

  /// Onde começa o verso seguinte ([total] quando é o último).
  final Duration end;
}

/// Acha o refrão de uma letra sincronizada: o maior bloco de versos seguidos que
/// aparece mais de uma vez. Devolve cada vez que ele é cantado, em ordem; lista
/// vazia se a letra não se repete.
List<LyricBlock> findChorus(Lyrics lyrics, Duration total) {
  if (!lyrics.synced) return const [];
  // Só os versos com texto; as marcas vazias servem para saber onde acabam.
  final verses = <int>[];
  final text = <String>[];
  for (var i = 0; i < lyrics.lines.length; i++) {
    final t = foldText(lyrics.lines[i].text)
        .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
        .trim();
    if (t.isEmpty) continue;
    verses.add(i);
    text.add(t);
  }

  Duration endOf(int last) {
    final next = verses[last] + 1;
    return next < lyrics.lines.length ? lyrics.lines[next].time : total;
  }

  var best = const <LyricBlock>[];
  var bestScore = 0;
  final n = text.length;
  for (var i = 0; i < n; i++) {
    for (var len = 2; len <= 12 && i + len <= n; len++) {
      final starts = [i];
      var j = i + len;
      while (j + len <= n) {
        var k = 0;
        while (k < len && text[i + k] == text[j + k]) {
          k++;
        }
        if (k == len) {
          starts.add(j);
          j += len;
        } else {
          j++;
        }
      }
      if (starts.length < 2) break; // um bloco maior também não se repetiria
      final blocks = [
        for (final s in starts)
          LyricBlock(lyrics.lines[verses[s]].time, endOf(s + len - 1)),
      ];
      final size = blocks.first.end - blocks.first.start;
      if (size < const Duration(seconds: 6) ||
          size > const Duration(seconds: 75)) {
        continue;
      }
      // Blocos maiores ganham; entre iguais, o que se repete mais.
      final score = len * 10 + starts.length;
      if (score > bestScore) {
        bestScore = score;
        best = blocks;
      }
    }
  }
  return best;
}

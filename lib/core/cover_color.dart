import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

class _Bucket {
  double w = 0, r = 0, g = 0, b = 0;
  Color? get mean => w == 0
      ? null
      : Color.fromARGB(255, (r / w).round(), (g / w).round(), (b / w).round());
}

/// Histograma de matiz dos pixels coloridos (descarta cinzas, quase-preto e
/// quase-branco). Cada balde pesa pela saturação e brilho dos pixels.
List<_Bucket> _hueBuckets(Uint8List rgba) {
  const buckets = 12;
  final out = List.generate(buckets, (_) => _Bucket());
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final mx = (r > g ? (r > b ? r : b) : (g > b ? g : b)) / 255;
    final mn = (r < g ? (r < b ? r : b) : (g < b ? g : b)) / 255;
    final s = mx == 0 ? 0.0 : (mx - mn) / mx;
    if (s < 0.25 || mx < 0.2 || mx > 0.97) continue;
    final hue = HSVColor.fromColor(Color.fromARGB(255, r, g, b)).hue;
    final k = (hue / 360 * buckets).floor() % buckets;
    final w = s * mx;
    out[k]
      ..w += w
      ..r += r * w
      ..g += g * w
      ..b += b * w;
  }
  return out;
}

/// Cor de destaque de uma capa, sem pacotes extras: histograma de matiz nos pixels
/// coloridos (descarta cinzas, quase-preto e quase-branco) e média do matiz dominante.
/// [rgba] são pixels RGBA de 8 bits. Null se a imagem for praticamente cinza.
Color? pickAccent(Uint8List rgba) {
  final buckets = _hueBuckets(rgba);
  var best = -1;
  var bestW = 0.0;
  for (var k = 0; k < buckets.length; k++) {
    if (buckets[k].w > bestW) {
      bestW = buckets[k].w;
      best = k;
    }
  }
  return best < 0 ? null : buckets[best].mean;
}

/// Cores de uma capa: a dominante e, se houver, uma segunda bem diferente.
class CoverPalette {
  const CoverPalette({this.primary, this.secondary, this.luma = 0.3});

  /// Null se a capa for praticamente cinza (preto e branco).
  final Color? primary;
  final Color? secondary;

  /// Brilho médio da capa (0 a 1); orienta o tom de cinza das capas sem cor.
  final double luma;
}

/// Duas cores dominantes: a segunda precisa ter peso relevante e ficar a pelo
/// menos dois baldes (60°) de distância da primeira.
CoverPalette pickPalette(Uint8List rgba) {
  final buckets = _hueBuckets(rgba);
  var best = -1;
  var bestW = 0.0;
  for (var k = 0; k < buckets.length; k++) {
    if (buckets[k].w > bestW) {
      bestW = buckets[k].w;
      best = k;
    }
  }
  var luma = 0.0;
  var n = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    luma += (0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2]) / 255;
    n++;
  }
  luma = n == 0 ? 0.3 : luma / n;
  if (best < 0) return CoverPalette(luma: luma);
  var second = -1;
  var secondW = 0.0;
  for (var k = 0; k < buckets.length; k++) {
    final d = (k - best).abs();
    final apart = d > 1 && d < buckets.length - 1;
    if (apart && buckets[k].w > secondW && buckets[k].w >= bestW * 0.3) {
      secondW = buckets[k].w;
      second = k;
    }
  }
  return CoverPalette(
    primary: buckets[best].mean,
    secondary: second < 0 ? null : buckets[second].mean,
    luma: luma,
  );
}

/// Versão escura e viva de [c], para fundos atrás de texto claro.
Color backdropTone(Color c, {double lightness = 0.28}) {
  final h = HSLColor.fromColor(c);
  return h
      .withSaturation(h.saturation.clamp(0.5, 0.9))
      .withLightness(lightness)
      .toColor();
}

/// Versão clara e viva de [c], para o que precisa saltar sobre o fundo (progresso).
Color brightTone(Color c) {
  final h = HSLColor.fromColor(c);
  return h
      .withSaturation(h.saturation.clamp(0.55, 0.95))
      .withLightness(h.lightness.clamp(0.62, 0.74))
      .toColor();
}

final Map<String, CoverPalette> _paletteCache = {};

Future<Uint8List?> _tinyRgba(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 32,
      targetHeight: 32,
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Lê a capa em baixa resolução e calcula a paleta (com cache por caminho).
Future<CoverPalette> paletteFromFile(String path) async {
  final known = _paletteCache[path];
  if (known != null) return known;
  final rgba = await _tinyRgba(path);
  return _paletteCache[path] = rgba == null
      ? const CoverPalette()
      : pickPalette(rgba);
}

final Map<String, Color?> _cache = {};

/// Lê a capa em baixa resolução e calcula o destaque (com cache por caminho).
Future<Color?> accentFromFile(String path) async {
  if (_cache.containsKey(path)) return _cache[path];
  final rgba = await _tinyRgba(path);
  return _cache[path] = rgba == null ? null : pickAccent(rgba);
}

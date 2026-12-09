import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Cor de destaque de uma capa, sem pacotes extras: histograma de matiz nos pixels
/// coloridos (descarta cinzas, quase-preto e quase-branco) e média do matiz dominante.
/// [rgba] são pixels RGBA de 8 bits. Null se a imagem for praticamente cinza.
Color? pickAccent(Uint8List rgba) {
  const buckets = 12;
  final weight = List<double>.filled(buckets, 0);
  final sumR = List<double>.filled(buckets, 0);
  final sumG = List<double>.filled(buckets, 0);
  final sumB = List<double>.filled(buckets, 0);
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
    weight[k] += w;
    sumR[k] += r * w;
    sumG[k] += g * w;
    sumB[k] += b * w;
  }
  var best = -1;
  var bestW = 0.0;
  for (var k = 0; k < buckets; k++) {
    if (weight[k] > bestW) {
      bestW = weight[k];
      best = k;
    }
  }
  if (best < 0) return null;
  return Color.fromARGB(
    255,
    (sumR[best] / weight[best]).round(),
    (sumG[best] / weight[best]).round(),
    (sumB[best] / weight[best]).round(),
  );
}

final Map<String, Color?> _cache = {};

/// Lê a capa em baixa resolução e calcula o destaque (com cache por caminho).
Future<Color?> accentFromFile(String path) async {
  if (_cache.containsKey(path)) return _cache[path];
  Color? result;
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
    if (data != null) result = pickAccent(data.buffer.asUint8List());
  } catch (_) {
    result = null;
  }
  _cache[path] = result;
  return result;
}

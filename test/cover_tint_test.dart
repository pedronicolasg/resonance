import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resonance/core/cover_color.dart';
import 'package:resonance/ui/widgets/cover_tint.dart';

/// Grava um PNG liso 32x32 com a cor dada.
Future<String> solidPng(Directory dir, String name, Color color) async {
  final rec = ui.PictureRecorder();
  Canvas(rec)
      .drawRect(const Rect.fromLTWH(0, 0, 32, 32), Paint()..color = color);
  final image = await rec.endRecording().toImage(32, 32);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/$name.png')
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
  return file.path;
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('tint'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<Color?> accentShown(WidgetTester tester, String? path) async {
    Color? seen;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: CoverTint(
          path: path,
          child: Builder(
            builder: (context) {
              seen = CoverAccent.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    return seen;
  }

  testWidgets('capa colorida: o fundo e o destaque ganham a cor da capa', (
    tester,
  ) async {
    final path = await tester.runAsync(
      () async => solidPng(tmp, 'vermelha', const Color(0xFFD02020)),
    );
    // A leitura da imagem usa E/S de verdade: aquece o cache fora do relógio falso.
    await tester.runAsync(() => paletteFromFile(path!));

    final accent = await accentShown(tester, path);
    expect(accent, isNotNull);
    expect(accent!.r, greaterThan(accent.b));
    expect(accent.r, greaterThan(accent.g));

    // O fundo é um degradê vivo (não mais um cinza discreto).
    final box = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .first;
    final gradient =
        (box.decoration! as BoxDecoration).gradient! as LinearGradient;
    final top = gradient.colors.first;
    expect(top.r, greaterThan(top.g + 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('capa em preto e branco: sem destaque, fundo em cinza', (
    tester,
  ) async {
    final path = await tester.runAsync(
      () async => solidPng(tmp, 'cinza', const Color(0xFFB0B0B0)),
    );
    await tester.runAsync(() => paletteFromFile(path!));
    expect(await accentShown(tester, path), isNull);
    final box = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .first;
    final top = ((box.decoration! as BoxDecoration).gradient! as LinearGradient)
        .colors
        .first;
    // Mais claro que o fundo preto, e sem cor.
    expect(top.r, greaterThan(0.08));
    expect((top.r - top.b).abs(), lessThan(0.01));
  });

  testWidgets('sem "Tom da capa" (sem caminho) nada muda', (tester) async {
    expect(await accentShown(tester, null), isNull);
  });
}

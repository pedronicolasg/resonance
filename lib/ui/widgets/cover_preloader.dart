import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../state/app_scope.dart';
import 'media.dart';

/// Deixa pronta a capa da próxima música da fila: resolve o arquivo (álbum já
/// em cache, quando for o mesmo) e decodifica a imagem nos tamanhos em que ela
/// vai aparecer, para a troca de faixa não piscar. Não desenha nada.
class CoverPreloader extends StatefulWidget {
  const CoverPreloader({super.key, required this.child});
  final Widget child;

  @override
  State<CoverPreloader> createState() => _CoverPreloaderState();
}

class _CoverPreloaderState extends State<CoverPreloader> {
  final List<StreamSubscription<void>> _subs = [];
  String? _done;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subs.isNotEmpty) return;
    final handler = AppScope.of(context).handler;
    // Faixa atual e fila (inclusive aleatório/repetir) mudam quem é a próxima.
    _subs
      ..add(handler.mediaItem.listen((_) => _schedule()))
      ..add(handler.queue.listen((_) => _schedule()));
  }

  void _schedule() {
    // Deixa o handler terminar de atualizar a fila antes de olhar a próxima.
    scheduleMicrotask(() {
      if (mounted) unawaited(_preload());
    });
  }

  Future<void> _preload() async {
    final app = AppScope.of(context);
    final next = app.handler.nextTrack;
    if (next == null) return;
    final path = await app.artwork.pathFor(next);
    if (path == null || !mounted || _done == path) return;
    _done = path;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final side = MediaQuery.sizeOf(context).shortestSide;
    // Miniatura da barra/lista, painel lateral e a capa grande do player.
    for (final size in {56.0, 300.0, side * 0.86}) {
      if (!mounted) return;
      try {
        await precacheImage(
          ResizeImage(FileImage(File(path)), width: coverCacheWidth(size, dpr)),
          context,
        );
      } catch (_) {
        // capa ilegível: o CoverArt mostra a arte padrão
      }
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

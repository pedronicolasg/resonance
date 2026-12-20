import 'package:material_ui/material_ui.dart';

import '../../data/music_scope.dart';
import '../../design/design.dart';
import '../../state/app_controller.dart';

/// Mostra o conteúdo quando a biblioteca está pronta e, nos demais casos
/// (carregando, sem permissão, erro, vazia), o estado correspondente.
class LibraryGate extends StatelessWidget {
  const LibraryGate({super.key, required this.app, required this.builder});
  final AppController app;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    switch (app.status) {
      case LibraryStatus.loading:
        return app.tracks.isEmpty
            ? const TrackListSkeleton()
            : builder(context);
      case LibraryStatus.denied:
        return StateMessage(
          icon: Icons.lock_outline_rounded,
          title: 'Permita o acesso ao áudio',
          message:
              'O RESONANCE precisa dessa permissão para listar as músicas. '
              'Ele só usa a pasta $musicDisplayPath e suas subpastas.',
          actions: [
            AppButton(
              label: 'Permitir acesso',
              onPressed: () => app.scan(requestPermission: true),
            ),
            AppButton(
              label: 'Abrir ajustes',
              style: AppButtonStyle.outline,
              onPressed: app.source.openAppSettings,
            ),
          ],
        );
      case LibraryStatus.error:
        return StateMessage(
          icon: Icons.error_outline_rounded,
          title: 'Não foi possível ler a pasta Music',
          message: app.errorMessage ?? 'Tente atualizar a biblioteca.',
          actions: [
            AppButton(label: 'Tentar de novo', onPressed: () => app.scan()),
          ],
        );
      case LibraryStatus.empty:
        return StateMessage(
          icon: Icons.folder_open_rounded,
          title: 'Nenhuma música em Music',
          message:
              'Copie seus arquivos de áudio para $musicDisplayPath (subpastas valem) e atualize.',
          actions: [
            AppButton(
              label: 'Atualizar biblioteca',
              onPressed: () => app.scan(),
            ),
          ],
        );
      case LibraryStatus.ready:
        return builder(context);
    }
  }
}

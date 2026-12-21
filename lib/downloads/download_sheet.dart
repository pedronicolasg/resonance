import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../state/app_controller.dart';
import 'download_errors.dart';
import 'download_manager.dart';

Future<void> openDownloadSheet(BuildContext context, AppController app) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => DownloadSheet(app: app),
    );

/// A mesma tela, em diálogo, no computador.
Future<void> showDownloadDialog(BuildContext context, AppController app) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: SizedBox(width: 480, child: DownloadSheet(app: app)),
      ),
    );

/// "Baixar para ouvir offline". Fechar a folha não interrompe o download.
class DownloadSheet extends StatefulWidget {
  const DownloadSheet({super.key, required this.app});
  final AppController app;

  @override
  State<DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends State<DownloadSheet> {
  late final DownloadManager _manager = widget.app.downloads!;
  late final _url = TextEditingController(
    text: _manager.busy ? _manager.url : '',
  );
  String? _playlistId;
  bool _wholePlaylist = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    FocusScope.of(context).unfocus();
    await widget.app.source
        .requestPermission(); // inclui POST_NOTIFICATIONS (Android 13+)
    if (!mounted) return;
    // O download segue por conta própria: o andamento fica no ícone flutuante
    // e o usuário volta a usar o app.
    unawaited(
      _manager.start(
        _url.text,
        playlistId: _playlistId,
        wholePlaylist: _wholePlaylist,
      ),
    );
    _closeIfStarted();
  }

  /// Fecha a folha quando o download começou; com link inválido ela fica aberta
  /// para mostrar o erro.
  void _closeIfStarted() {
    if (_manager.status != DownloadStatus.failed && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Sp.x6,
        Sp.x2,
        Sp.x6,
        Sp.x5 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final busy = _manager.busy;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Baixar para ouvir offline', style: Type.h3),
                const SizedBox(height: Sp.x4),
                TextField(
                  controller: _url,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Link do YouTube (vídeo ou playlist)',
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: _url,
                  builder: (context, value, _) =>
                      switch (playlistLink(value.text)) {
                        PlaylistLink.none => const SizedBox.shrink(),
                        PlaylistLink.only => Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Todas as músicas da playlist serão baixadas.',
                            style: context.tt.bodyMedium!.copyWith(
                              color: Tone.textDim,
                            ),
                          ),
                        ),
                        PlaylistLink.optional => StatefulBuilder(
                          builder: (context, setBox) => CheckboxListTile(
                            value: _wholePlaylist,
                            onChanged: busy
                                ? null
                                : (v) => setBox(() => _wholePlaylist = v!),
                            title: const Text('Baixar a playlist inteira'),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      },
                ),
                if (widget.app.playlists.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: _playlistId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Adicionar à playlist',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Só na biblioteca'),
                      ),
                      for (final p in widget.app.playlists)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(p.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: busy ? null : (v) => _playlistId = v,
                  ),
                ],
                const SizedBox(height: 16),
                if (busy) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: _manager.status == DownloadStatus.downloading
                          ? _manager.percent / 100
                          : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_manager.statusText.isNotEmpty) ...[
                  Text(
                    _manager.cancelling ? 'Cancelando…' : _manager.statusText,
                    style: context.tt.bodyMedium!.copyWith(color: Tone.textDim),
                  ),
                  const SizedBox(height: 12),
                ],
                if (busy)
                  AppButton(
                    expand: true,
                    style: AppButtonStyle.outline,
                    onPressed: _manager.cancelling ? null : _manager.cancel,
                    label: 'Cancelar',
                  )
                else ...[
                  AppButton(expand: true, onPressed: _start, label: 'Baixar'),
                  if (_manager.status == DownloadStatus.failed &&
                      _manager.url != null) ...[
                    const SizedBox(height: 8),
                    AppButton(
                      expand: true,
                      style: AppButtonStyle.outline,
                      onPressed: () {
                        unawaited(_manager.retry());
                        _closeIfStarted();
                      },
                      label: 'Tentar de novo',
                    ),
                  ],
                ],
                const SizedBox(height: Sp.x3),
                const Eyebrow('Para uso pessoal e offline'),
              ],
            ),
          );
        },
      ),
    );
  }
}

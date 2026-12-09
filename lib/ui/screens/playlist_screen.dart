import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/track_row.dart';
import '../widgets/track_sheets.dart';
import 'song_picker_screen.dart';

/// Playlist criada pelo usuário.
void openPlaylist(BuildContext context, String playlistId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlaylistScreen(playlistId: playlistId),
    ),
  );
}

/// Lista automática (favoritas, recentes, mais tocadas...).
void openAuto(BuildContext context, AutoList list) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => PlaylistScreen(auto: list)));
}

/// Uma playlist ([playlistId]) ou uma lista automática ([auto]).
class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({super.key, this.playlistId, this.auto})
    : assert(playlistId != null || auto != null);
  final String? playlistId;
  final AutoList? auto;

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  String _query = '';

  bool get _isAuto => widget.auto != null;

  Future<void> _rename(BuildContext context, AppController app) async {
    final p = app.playlistById(widget.playlistId!);
    if (p == null) return;
    final name = await promptName(
      context,
      title: 'Renomear playlist',
      action: 'Salvar',
      initial: p.name,
    );
    if (name != null) await app.renamePlaylist(p.id, name);
  }

  Future<void> _delete(BuildContext context, AppController app) async {
    final p = app.playlistById(widget.playlistId!);
    if (p == null) return;
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Excluir playlist?'),
        content: Text(
          '"${p.name}" será removida. As músicas continuam na sua pasta Music.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await app.deletePlaylist(p.id);
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final playlist = _isAuto ? null : app.playlistById(widget.playlistId!);
        if (!_isAuto && playlist == null) {
          return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
        }
        final all = _isAuto
            ? app.autoTracks(widget.auto!)
            : app.tracksOf(playlist!);
        final q = foldText(_query.trim());
        final tracks = q.isEmpty
            ? all
            : [
                for (final t in all)
                  if (foldText(t.title).contains(q) ||
                      foldText(t.artist).contains(q) ||
                      foldText(t.album).contains(q))
                    t,
              ];
        final missing = _isAuto ? const <String>[] : app.missingOf(playlist!);
        final title = _isAuto
            ? AppController.autoTitle(widget.auto!)
            : playlist!.name;
        final total = all.fold<Duration>(
          Duration.zero,
          (a, t) => a + t.duration,
        );
        final c = context.rt;

        final header = Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.tt.headlineMedium),
              const SizedBox(height: 4),
              Text(
                all.isEmpty
                    ? 'Sem músicas'
                    : '${all.length} ${all.length == 1 ? 'música' : 'músicas'}, ${_fmtTotal(total)}',
                style: context.tt.bodySmall,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: tracks.isEmpty
                        ? null
                        : () => app.playAll(tracks),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Reproduzir'),
                  ),
                  OutlinedButton.icon(
                    onPressed: tracks.isEmpty
                        ? null
                        : () => app.playAll(tracks, shuffle: true),
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Aleatório'),
                  ),
                  if (!_isAuto)
                    OutlinedButton.icon(
                      onPressed: () => openSongPicker(context, playlist!.id),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Adicionar'),
                    ),
                ],
              ),
              if (all.length > 8) ...[
                const SizedBox(height: 16),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: c.surface,
                    shape: c.cut(14),
                  ),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Buscar nesta lista',
                      prefixIcon: Icon(Icons.search_rounded, color: c.textDim),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
              ],
              if (all.isNotEmpty && tracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    'Nada encontrado para "$_query".',
                    style: context.tt.bodyMedium,
                  ),
                ),
            ],
          ),
        );

        final footer = missing.isEmpty
            ? null
            : _MissingSection(
                keys: missing,
                onRemove: (k) => app.removeFromPlaylist(playlist!.id, k),
                onRemoveAll: () => app.removeMissingFromPlaylist(playlist!.id),
              );

        Widget body;
        if (all.isEmpty && missing.isEmpty) {
          body = ListView(
            children: [
              header,
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  _isAuto ? AppController.autoEmptyHint(widget.auto!) : 'Esta playlist está vazia. Use Adicionar para escolher músicas da biblioteca.',
                  style: context.tt.bodyMedium!.copyWith(color: c.textDim),
                ),
              ),
            ],
          );
        } else if (_isAuto || q.isNotEmpty || tracks.isEmpty) {
          body = TrackListView(
            tracks: tracks,
            header: header,
            footer: q.isEmpty ? footer : null,
          );
        } else {
          body = NowPlayingKey(
            builder: (context, currentKey, playing) =>
                ReorderableListView.builder(
                  header: header,
                  footer: footer,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: tracks.length,
                  onReorderItem: (o, n) =>
                      app.movePlaylistItem(playlist!.id, o, n),
                  itemBuilder: (context, i) {
                    final t = tracks[i];
                    final cur = t.key == currentKey;
                    return KeyedSubtree(
                      key: ValueKey('${t.key}#$i'),
                      child: TrackRow(
                        track: t,
                        isCurrent: cur,
                        isPlaying: cur && playing,
                        onTap: () => app.playList(tracks, i),
                        removeLabel: 'Remover desta playlist',
                        onRemove: () =>
                            app.removeFromPlaylist(playlist!.id, t.key),
                        trailingExtra: ReorderableDragStartListener(
                          index: i,
                          child: const SizedBox(
                            width: 40,
                            height: 48,
                            child: Icon(Icons.drag_handle_rounded),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            actions: [
              if (!_isAuto)
                PopupMenuButton<String>(
                  tooltip: 'Mais ações',
                  onSelected: (v) => v == 'rename'
                      ? _rename(context, app)
                      : _delete(context, app),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Renomear')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Excluir playlist'),
                    ),
                  ],
                ),
            ],
          ),
          body: body,
        );
      },
    );
  }

  static String _fmtTotal(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return h > 0 ? '$h h $m min' : '${d.inMinutes} min';
  }
}

/// Faixas da playlist cujo arquivo não está mais na pasta Music. Ficam salvas
/// caso o arquivo volte; o usuário pode removê-las.
class _MissingSection extends StatelessWidget {
  const _MissingSection({
    required this.keys,
    required this.onRemove,
    required this.onRemoveAll,
  });
  final List<String> keys;
  final ValueChanged<String> onRemove;
  final VoidCallback onRemoveAll;

  static String _nameOf(String key) {
    final file = key.substring(key.lastIndexOf('/') + 1);
    final dot = file.lastIndexOf('.');
    return dot > 0 ? file.substring(0, dot) : file;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  keys.length == 1
                      ? '1 faixa indisponível'
                      : '${keys.length} faixas indisponíveis',
                  style: context.tt.titleMedium,
                ),
              ),
              TextButton(onPressed: onRemoveAll, child: const Text('Remover')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            'Os arquivos não estão na pasta Music. Se voltarem, as faixas reaparecem sozinhas.',
            style: context.tt.bodySmall!.copyWith(color: c.textDim),
          ),
        ),
        for (final k in keys)
          ListTile(
            key: ValueKey('missing:$k'),
            leading: Icon(Icons.music_off_outlined, color: c.textDim),
            title: Text(
              _nameOf(k),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textDim),
            ),
            subtitle: const Text('Faixa indisponível'),
            trailing: IconButton(
              tooltip: 'Remover da playlist',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => onRemove(k),
            ),
          ),
      ],
    );
  }
}

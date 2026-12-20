import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../design/design.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../shell/shell_nav.dart';
import '../widgets/collection_hero.dart';
import '../widgets/detail_bar.dart';
import '../widgets/media.dart';
import '../widgets/track_row.dart';
import '../widgets/track_sheets.dart';
import 'song_picker_screen.dart';

/// Playlist criada pelo usuário.
void openPlaylist(BuildContext context, String playlistId) {
  ShellNav.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => PlaylistScreen(playlistId: playlistId),
    ),
  );
}

/// Lista automática (favoritas, recentes, mais tocadas...).
void openAuto(BuildContext context, AutoList list) {
  ShellNav.push(
    context,
    MaterialPageRoute<void>(builder: (_) => PlaylistScreen(auto: list)),
  );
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
    final ok = await showConfirm(
      context,
      title: 'Excluir playlist?',
      message:
          '"${p.name}" será removida. As músicas continuam na sua pasta Music.',
      action: 'Excluir',
    );
    if (ok) {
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
          return Scaffold(
            appBar: detailBar(context),
            body: const SizedBox.shrink(),
          );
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
        final gut = gutterFor(MediaQuery.sizeOf(context).width);

        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CollectionHero(
              eyebrow: _isAuto ? 'Lista automática' : 'Playlist',
              title: title,
              meta: all.isEmpty
                  ? 'Sem músicas'
                  : '${all.length} ${all.length == 1 ? 'música' : 'músicas'} · ${_fmtTotal(total)}',
              cover: (size) => CollectionCover(
                tracks: all,
                size: size,
                icon: _isAuto
                    ? _autoIcon(widget.auto!)
                    : Icons.queue_music_rounded,
              ),
              actions: [
                AppButton(
                  icon: Icons.play_arrow_rounded,
                  label: 'Reproduzir',
                  onPressed: tracks.isEmpty ? null : () => app.playAll(tracks),
                ),
                AppButton(
                  icon: Icons.shuffle_rounded,
                  label: 'Aleatório',
                  style: AppButtonStyle.outline,
                  onPressed: tracks.isEmpty
                      ? null
                      : () => app.playAll(tracks, shuffle: true),
                ),
                if (!_isAuto)
                  AppIconButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Adicionar músicas',
                    onPressed: () => openSongPicker(context, playlist!.id),
                  ),
              ],
            ),
            if (all.length > 8)
              Padding(
                padding: EdgeInsets.fromLTRB(gut, 0, gut, Sp.x3),
                child: SearchField(
                  hint: 'Buscar nesta lista',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            if (all.isNotEmpty && tracks.isEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(gut, Sp.x6, gut, 0),
                child: Text(
                  'Nada encontrado para "$_query".',
                  style: context.tt.bodyMedium!.copyWith(color: Tone.textDim),
                ),
              ),
          ],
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
                padding: EdgeInsets.fromLTRB(gut, Sp.x4, gut, 0),
                child: Text(
                  _isAuto ? AppController.autoEmptyHint(widget.auto!) : 'Esta playlist está vazia. Use Adicionar para escolher músicas da biblioteca.',
                  style: context.tt.bodyMedium!.copyWith(color: Tone.textDim),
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
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, index, anim) => Material(
                    color: Tone.s3,
                    elevation: 0,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(Rad.md),
                      side: const BorderSide(color: Tone.lineStrong),
                    ),
                    child: child,
                  ),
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
                            width: 36,
                            height: 48,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: Tone.textMute,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          );
        }

        return Scaffold(
          appBar: detailBar(
            context,
            actions: [
              if (!_isAuto)
                PopupMenuButton<String>(
                  tooltip: 'Mais ações',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (v) => v == 'rename'
                      ? _rename(context, app)
                      : _delete(context, app),
                  itemBuilder: (_) => [
                    menuItem('rename', 'Renomear', Icons.edit_outlined),
                    menuItem(
                      'delete',
                      'Excluir playlist',
                      Icons.delete_outline_rounded,
                    ),
                  ],
                ),
            ],
          ),
          body: ContentWidth(max: 960, child: body),
        );
      },
    );
  }

  static IconData _autoIcon(AutoList l) => switch (l) {
    AutoList.favorites => Icons.favorite_rounded,
    AutoList.recentlyPlayed => Icons.history_rounded,
    AutoList.mostPlayed => Icons.trending_up_rounded,
    AutoList.recentlyAdded => Icons.new_releases_outlined,
  };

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
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(gut, Sp.x6, Sp.x3, Sp.x1),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  keys.length == 1
                      ? '1 faixa indisponível'
                      : '${keys.length} faixas indisponíveis',
                  style: Type.title,
                ),
              ),
              AppButton(
                label: 'Remover',
                compact: true,
                style: AppButtonStyle.ghost,
                onPressed: onRemoveAll,
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(gut, 0, gut, Sp.x2),
          child: const Text(
            'Os arquivos não estão na pasta Music. Se voltarem, as faixas reaparecem sozinhas.',
            style: Type.small,
          ),
        ),
        for (final k in keys)
          Padding(
            key: ValueKey('missing:$k'),
            padding: EdgeInsets.fromLTRB(gut, Sp.x1, Sp.x2, Sp.x1),
            child: Row(
              children: [
                const Icon(Icons.music_off_outlined, color: Tone.textMute),
                const SizedBox(width: Sp.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nameOf(k),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Type.title.copyWith(color: Tone.textDim),
                      ),
                      const Text('Faixa indisponível', style: Type.small),
                    ],
                  ),
                ),
                IconAction(
                  tooltip: 'Remover da playlist',
                  icon: Icons.close_rounded,
                  onPressed: () => onRemove(k),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

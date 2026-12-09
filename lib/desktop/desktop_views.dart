import 'package:material_ui/material_ui.dart';

import '../downloads/download_sheet.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/collections.dart';
import '../data/music_scope.dart';
import '../data/track.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../ui/widgets/common.dart';
import 'desktop_nav.dart';
import 'desktop_sidebar.dart';
import 'desktop_dialogs.dart';
import '../ui/widgets/track_sheets.dart' show promptName;
import 'track_table.dart';

const _pagePadding = 28.0;

/// Cabeçalho de página: título grande e, à direita, o que a página oferecer (busca).
class _PageTitle extends StatelessWidget {
  const _PageTitle({required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePadding, 24, _pagePadding, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.tt.headlineLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: context.dimStyle),
              ],
            ],
          ),
          if (trailing != null) ...[
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: trailing),
            ),
          ],
        ],
      ),
    );
  }
}

/// Busca da biblioteca. Ctrl+F (Cmd+F) foca aqui; a consulta vale para músicas, álbuns e artistas.
class DesktopSearchField extends StatefulWidget {
  const DesktopSearchField({super.key});

  @override
  State<DesktopSearchField> createState() => _DesktopSearchFieldState();
}

class _DesktopSearchFieldState extends State<DesktopSearchField> {
  late final TextEditingController _ctrl;
  AppController? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_app == null) {
      _app = AppScope.of(context);
      _ctrl = TextEditingController(text: _app!.query);
      _app!.addListener(_sync);
    }
  }

  // Consulta limpa por outro lugar (ex.: botão Limpar): reflete no campo.
  void _sync() {
    if (_app!.query != _ctrl.text) _ctrl.text = _app!.query;
  }

  @override
  void dispose() {
    _app?.removeListener(_sync);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final app = AppScope.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.surface, shape: c.cut(12)),
        child: TextField(
          controller: _ctrl,
          focusNode: DesktopScope.of(context).searchFocus,
          onChanged: app.setQuery,
          decoration: InputDecoration(
            hintText: 'Buscar título, artista ou álbum',
            prefixIcon: Icon(Icons.search_rounded, color: c.textDim, size: 20),
            suffixIcon: _ctrl.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpar busca',
                    iconSize: 18,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => app.setQuery(''),
                  ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- músicas

class DesktopSongsView extends StatelessWidget {
  const DesktopSongsView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final state = _libraryState(context, app);
        if (state != null) return state;
        final visible = app.visible;
        final filtered = app.query.isNotEmpty || app.favoritesOnly;
        return DesktopTrackTable(
          tracks: visible,
          sort: app.sort,
          onSort: app.setSort,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PageTitle(
                title: 'Músicas',
                subtitle: filtered
                    ? '${visible.length} resultados'
                    : '${visible.length} músicas',
                trailing: const DesktopSearchField(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  _pagePadding,
                  16,
                  _pagePadding,
                  12,
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: visible.isEmpty
                          ? null
                          : () => app.playAll(visible),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Reproduzir'),
                    ),
                    OutlinedButton.icon(
                      onPressed: visible.isEmpty
                          ? null
                          : () => app.playAll(visible, shuffle: true),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Aleatório'),
                    ),
                    FilterChip(
                      label: const Text('Favoritas'),
                      avatar: Icon(
                        app.favoritesOnly
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                      ),
                      selected: app.favoritesOnly,
                      showCheckmark: false,
                      onSelected: app.setFavoritesOnly,
                    ),
                    if (app.downloads != null)
                      IconButton(
                        tooltip: 'Baixar para ouvir offline',
                        icon: const Icon(Icons.download_rounded),
                        onPressed: () => showDownloadDialog(context, app),
                      ),
                    IconButton(
                      tooltip: 'Atualizar biblioteca',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: app.status == LibraryStatus.loading
                          ? null
                          : () => app.scan(),
                    ),
                    if (app.status == LibraryStatus.loading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
              if (visible.isEmpty && app.query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _pagePadding,
                    8,
                    _pagePadding,
                    0,
                  ),
                  child: Text(
                    'Nada encontrado para "${app.query}".',
                    style: context.tt.bodyMedium,
                  ),
                ),
              if (visible.isEmpty && app.query.isEmpty && app.favoritesOnly)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _pagePadding,
                    8,
                    _pagePadding,
                    0,
                  ),
                  child: Text(
                    'Você ainda não favoritou nenhuma música.',
                    style: context.tt.bodyMedium,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Carregando, erro ou biblioteca vazia; null quando há músicas para mostrar.
Widget? _libraryState(BuildContext context, AppController app) {
  switch (app.status) {
    case LibraryStatus.loading:
      return app.tracks.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : null;
    case LibraryStatus.denied:
    case LibraryStatus.error:
      return StateMessage(
        icon: Icons.error_outline_rounded,
        title: 'Não foi possível ler a pasta de músicas',
        message:
            app.errorMessage ??
            'Confira se a pasta $musicDisplayPath existe e tente de novo.',
        actions: [
          FilledButton(
            onPressed: () => app.scan(),
            child: const Text('Tentar de novo'),
          ),
          OutlinedButton(
            onPressed: app.source.openAppSettings,
            child: const Text('Abrir pasta'),
          ),
        ],
      );
    case LibraryStatus.empty:
      return StateMessage(
        icon: Icons.folder_open_rounded,
        title: 'Nenhuma música na pasta Music',
        message:
            'Copie seus arquivos de áudio (mp3, flac, m4a, ogg, wav e outros) para $musicDisplayPath. '
            'Subpastas valem, e a biblioteca atualiza sozinha.',
        actions: [
          FilledButton(
            onPressed: app.source.openAppSettings,
            child: const Text('Abrir pasta'),
          ),
          OutlinedButton(
            onPressed: () => app.scan(),
            child: const Text('Atualizar biblioteca'),
          ),
          if (app.downloads != null)
            FilledButton(
              onPressed: () => showDownloadDialog(context, app),
              child: const Text('Baixar uma música'),
            ),
        ],
      );
    case LibraryStatus.ready:
      return null;
  }
}

// ------------------------------------------------------- álbuns e artistas

class DesktopGroupsView extends StatelessWidget {
  const DesktopGroupsView({super.key, required this.albums});
  final bool albums;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final state = _libraryState(context, app);
        if (state != null) return state;
        final q = foldText(app.query.trim());
        final source = albums ? app.albums : app.artists;
        final groups = q.isEmpty
            ? source
            : [
                for (final g in source)
                  if (foldText(g.name).contains(q) ||
                      (albums && foldText(g.subtitle).contains(q)))
                    g,
              ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PageTitle(
              title: albums ? 'Álbuns' : 'Artistas',
              subtitle:
                  '${groups.length} ${albums ? (groups.length == 1 ? 'álbum' : 'álbuns') : (groups.length == 1 ? 'artista' : 'artistas')}',
              trailing: const DesktopSearchField(),
            ),
            Expanded(
              child: groups.isEmpty
                  ? StateMessage(
                      icon: Icons.search_off_rounded,
                      title: 'Nada encontrado',
                      message: 'Nenhum resultado para "${app.query}".',
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        _pagePadding - 8,
                        16,
                        _pagePadding - 8,
                        28,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 210,
                            childAspectRatio: 0.8,
                          ),
                      itemCount: groups.length,
                      itemBuilder: (context, i) {
                        final g = groups[i];
                        return _GroupTile(
                          group: g,
                          onOpen: () => albums
                              ? nav.openAlbum(g.name)
                              : nav.openArtist(g.name),
                          onPlay: () => app.playAll(g.tracks),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _GroupTile extends StatefulWidget {
  const _GroupTile({
    required this.group,
    required this.onOpen,
    required this.onPlay,
  });
  final TrackGroup group;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  @override
  State<_GroupTile> createState() => _GroupTileState();
}

class _GroupTileState extends State<_GroupTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final g = widget.group;
    final n = g.tracks.length;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.all(10),
          decoration: ShapeDecoration(
            color: _hover ? c.surface : Colors.transparent,
            shape: BeveledRectangleBorder(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
              side: BorderSide(color: _hover ? c.outline : Colors.transparent),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final side = box.biggest.shortestSide;
                    return Stack(
                      children: [
                        CoverArt(track: g.cover, size: side, cut: side * 0.14),
                        if (_hover)
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: PlayBlock(
                              size: 44,
                              playing: false,
                              onPressed: widget.onPlay,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Text(
                g.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.titleSmall,
              ),
              Text(
                '${g.subtitle} · $n ${n == 1 ? 'música' : 'músicas'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------ detalhe de álbum/artista

String _fmtTotal(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  return h > 0
      ? '$h h $m min'
      : (d.inMinutes < 1 ? 'menos de 1 min' : '${d.inMinutes} min');
}

/// Cabeçalho grande de uma coleção: capa, título, resumo e ações.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.summary,
    required this.actions,
    this.icon,
  });
  final Track? cover;
  final IconData? icon;
  final String title;
  final String? subtitle;
  final String summary;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePadding, 24, _pagePadding, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              CoverArt(track: cover, size: 188, cut: 30),
              if (cover == null && icon != null)
                Icon(icon, size: 56, color: c.text),
            ],
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.headlineLarge,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleMedium!.copyWith(
                      color: c.textDim,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(summary, style: context.dimStyle),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DesktopCollectionView extends StatelessWidget {
  const DesktopCollectionView({
    super.key,
    required this.album,
    required this.name,
  });
  final bool album;
  final String name;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final group = album ? app.albumNamed(name) : app.artistNamed(name);
        if (group == null) {
          return const StateMessage(
            icon: Icons.music_off_outlined,
            title: 'Não encontrado',
            message: 'Essas músicas não estão mais na pasta Music.',
          );
        }
        final tracks = group.tracks;
        final summary =
            '${tracks.length} ${tracks.length == 1 ? 'música' : 'músicas'}, ${_fmtTotal(group.total)}';
        return DesktopTrackTable(
          tracks: tracks,
          header: _Hero(
            cover: group.cover,
            title: group.name,
            subtitle: group.subtitle,
            summary: summary,
            actions: [
              FilledButton.icon(
                onPressed: () => app.playAll(tracks),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Reproduzir'),
              ),
              OutlinedButton.icon(
                onPressed: () => app.playAll(tracks, shuffle: true),
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Aleatório'),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------ playlists e listas automáticas

class DesktopPlaylistView extends StatelessWidget {
  const DesktopPlaylistView({super.key, this.playlistId, this.auto})
    : assert(playlistId != null || auto != null);
  final String? playlistId;
  final AutoList? auto;

  bool get _isAuto => auto != null;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final playlist = _isAuto ? null : app.playlistById(playlistId!);
        if (!_isAuto && playlist == null) {
          return const StateMessage(
            icon: Icons.queue_music_rounded,
            title: 'Playlist não encontrada',
            message: 'Ela pode ter sido excluída.',
          );
        }
        final tracks = _isAuto
            ? app.autoTracks(auto!)
            : app.tracksOf(playlist!);
        final missing = _isAuto ? const <String>[] : app.missingOf(playlist!);
        final title = _isAuto ? AppController.autoTitle(auto!) : playlist!.name;
        final total = tracks.fold<Duration>(
          Duration.zero,
          (a, t) => a + t.duration,
        );
        final summary = tracks.isEmpty
            ? 'Sem músicas'
            : '${tracks.length} ${tracks.length == 1 ? 'música' : 'músicas'}, ${_fmtTotal(total)}';
        final icon = switch (auto) {
          AutoList.favorites => Icons.favorite_rounded,
          AutoList.recentlyPlayed => Icons.history_rounded,
          AutoList.mostPlayed => Icons.trending_up_rounded,
          AutoList.recentlyAdded => Icons.new_releases_outlined,
          null => Icons.queue_music_rounded,
        };

        final hero = _Hero(
          cover: tracks.isEmpty ? null : tracks.first,
          icon: icon,
          title: title,
          subtitle: _isAuto ? 'Lista automática' : 'Playlist',
          summary: summary,
          actions: [
            FilledButton.icon(
              onPressed: tracks.isEmpty ? null : () => app.playAll(tracks),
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
            if (!_isAuto) ...[
              OutlinedButton.icon(
                onPressed: () => showSongPickerDialog(context, playlist!.id),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Adicionar músicas'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mais ações',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (v) async {
                  if (v == 'rename') {
                    final name = await promptName(
                      context,
                      title: 'Renomear playlist',
                      action: 'Salvar',
                      initial: playlist!.name,
                    );
                    if (name != null) {
                      await app.renamePlaylist(playlist.id, name);
                    }
                  } else if (context.mounted) {
                    await confirmDeletePlaylist(context, app, nav, playlist!);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Renomear')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Excluir playlist'),
                  ),
                ],
              ),
            ],
          ],
        );

        if (tracks.isEmpty && missing.isEmpty) {
          return ListView(
            children: [
              hero,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _pagePadding),
                child: Text(
                  _isAuto ? AppController.autoEmptyHint(auto!) : 'Esta playlist está vazia. Use Adicionar músicas ou arraste músicas da biblioteca para ela, na lateral.',
                  style: context.tt.bodyMedium!.copyWith(
                    color: context.rt.textDim,
                  ),
                ),
              ),
            ],
          );
        }

        return DesktopTrackTable(
          tracks: tracks,
          header: hero,
          footer: missing.isEmpty
              ? null
              : _Missing(
                  keys: missing,
                  onRemove: (k) => app.removeFromPlaylist(playlist!.id, k),
                  onRemoveAll: () =>
                      app.removeMissingFromPlaylist(playlist!.id),
                ),
          onReorder: _isAuto
              ? null
              : (o, n) => app.movePlaylistItem(playlist!.id, o, n),
          removeLabel: _isAuto ? null : 'Remover desta playlist',
          onRemove: _isAuto
              ? null
              : (t) => app.removeFromPlaylist(playlist!.id, t.key),
        );
      },
    );
  }
}

/// Faixas da playlist cujo arquivo não está mais na pasta Music.
class _Missing extends StatelessWidget {
  const _Missing({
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePadding, 24, _pagePadding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  keys.length == 1
                      ? '1 faixa indisponível'
                      : '${keys.length} faixas indisponíveis',
                  style: context.tt.titleMedium,
                ),
              ),
              TextButton(
                onPressed: onRemoveAll,
                child: const Text('Remover da playlist'),
              ),
            ],
          ),
          Text(
            'Os arquivos não estão na pasta Music. Se voltarem, as faixas reaparecem sozinhas.',
            style: context.dimStyle,
          ),
          const SizedBox(height: 8),
          for (final k in keys)
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Icon(Icons.music_off_outlined, size: 18, color: c.textDim),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _nameOf(k),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textDim),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover da playlist',
                    iconSize: 18,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => onRemove(k),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

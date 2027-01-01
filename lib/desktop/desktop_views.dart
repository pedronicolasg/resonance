import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../data/collections.dart';
import '../data/music_scope.dart';
import '../design/design.dart';
import '../downloads/download_sheet.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../ui/screens/home_screen.dart';
import '../ui/widgets/cards.dart';
import '../ui/widgets/collection_hero.dart';
import '../ui/widgets/media.dart';
import '../ui/widgets/track_sheets.dart' show promptName;
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';
import 'desktop_sidebar.dart';
import 'track_table.dart';

const _pagePadding = 32.0;

/// Cabeçalho de página: legenda, título grande e, à direita, o que a página oferecer (busca).
class _PageTitle extends StatelessWidget {
  const _PageTitle({required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePadding, 28, _pagePadding, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null) ...[
                  Eyebrow(subtitle!),
                  const SizedBox(height: 8),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.display.copyWith(fontSize: 40),
                  ),
                ),
              ],
            ),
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
    final app = AppScope.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: SearchField(
        controller: _ctrl,
        focusNode: DesktopScope.of(context).searchFocus,
        onChanged: app.setQuery,
        hint: 'Buscar título, artista ou álbum',
      ),
    );
  }
}

// ------------------------------------------------------------------ início

class DesktopHomeView extends StatelessWidget {
  const DesktopHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final state = _libraryState(context, app);
        if (state != null) return state;
        return HomeContent(
          app: app,
          onOpenAlbum: nav.openAlbum,
          onOpenArtist: nav.openArtist,
          onOpenAuto: (l) => nav.go(DesktopRoute.autoList(l)),
          onOpenLibrary: (v) =>
              nav.go(v == 1 ? DesktopRoute.albums : DesktopRoute.artists),
        );
      },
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
                  20,
                  _pagePadding,
                  16,
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppButton(
                      icon: Icons.play_arrow_rounded,
                      label: 'Reproduzir',
                      onPressed: visible.isEmpty
                          ? null
                          : () => app.playAll(visible),
                    ),
                    AppButton(
                      icon: Icons.shuffle_rounded,
                      label: 'Aleatório',
                      style: AppButtonStyle.outline,
                      onPressed: visible.isEmpty
                          ? null
                          : () => app.playAll(visible, shuffle: true),
                    ),
                    FilterPill(
                      label: 'Favoritas',
                      icon: Icons.favorite_border_rounded,
                      selectedIcon: Icons.favorite_rounded,
                      selected: app.favoritesOnly,
                      onChanged: app.setFavoritesOnly,
                    ),
                    if (app.downloads != null)
                      IconAction(
                        tooltip: 'Baixar para ouvir offline',
                        icon: Icons.download_rounded,
                        color: Tone.text,
                        onPressed: () => showDownloadDialog(context, app),
                      ),
                    IconAction(
                      tooltip: 'Atualizar biblioteca',
                      icon: Icons.refresh_rounded,
                      color: Tone.text,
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
                    style: Type.body,
                  ),
                ),
              if (visible.isEmpty && app.query.isEmpty && app.favoritesOnly)
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    _pagePadding,
                    8,
                    _pagePadding,
                    0,
                  ),
                  child: Text(
                    'Você ainda não favoritou nenhuma música.',
                    style: Type.body,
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
      return app.tracks.isEmpty ? const TrackListSkeleton() : null;
    case LibraryStatus.denied:
    case LibraryStatus.error:
      return StateMessage(
        icon: Icons.error_outline_rounded,
        title: 'Não foi possível ler a pasta de músicas',
        message:
            app.errorMessage ??
            'Confira se a pasta $musicDisplayPath existe e tente de novo.',
        actions: [
          AppButton(label: 'Tentar de novo', onPressed: () => app.scan()),
          AppButton(
            label: 'Abrir pasta',
            style: AppButtonStyle.outline,
            onPressed: app.source.openAppSettings,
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
          AppButton(
            label: 'Abrir pasta',
            onPressed: app.source.openAppSettings,
          ),
          AppButton(
            label: 'Atualizar biblioteca',
            style: AppButtonStyle.outline,
            onPressed: () => app.scan(),
          ),
          if (app.downloads != null)
            AppButton(
              label: 'Baixar uma música',
              style: AppButtonStyle.outline,
              onPressed: () => showDownloadDialog(context, app),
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
                        _pagePadding - 6,
                        Sp.x4,
                        _pagePadding - 6,
                        Sp.x8,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220,
                            mainAxisExtent: 262,
                          ),
                      itemCount: groups.length,
                      itemBuilder: (context, i) {
                        final g = groups[i];
                        return CoverCard(
                          round: !albums,
                          track: g.cover,
                          title: g.name,
                          subtitle:
                              '${g.subtitle} · ${countLabel(g.tracks.length)}',
                          onTap: () => albums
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

// ------------------------------------------------------ detalhe de álbum/artista

String _fmtTotal(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  return h > 0
      ? '$h h $m min'
      : (d.inMinutes < 1 ? 'menos de 1 min' : '${d.inMinutes} min');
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
    final nav = DesktopScope.of(context);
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
        final albums = album
            ? const <TrackGroup>[]
            : knownGroups(groupAlbums(tracks));
        final summary =
            '${countLabel(tracks.length)} · ${_fmtTotal(group.total)}';
        return DesktopTrackTable(
          tracks: tracks,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CollectionHero(
                eyebrow: album ? 'Álbum' : 'Artista',
                title: group.name,
                subtitle: group.subtitle,
                meta: summary,
                cover: (size) => CoverArt(
                  track: group.cover,
                  size: size,
                  radius: album ? Rad.lg : size / 2,
                ),
                actions: [
                  AppButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Reproduzir',
                    onPressed: () => app.playAll(tracks),
                  ),
                  AppButton(
                    icon: Icons.shuffle_rounded,
                    label: 'Aleatório',
                    style: AppButtonStyle.outline,
                    onPressed: () => app.playAll(tracks, shuffle: true),
                  ),
                ],
              ),
              if (albums.length > 1) ...[
                const SectionHeader(
                  title: 'Álbuns',
                  padding: EdgeInsets.fromLTRB(
                    _pagePadding,
                    8,
                    _pagePadding,
                    8,
                  ),
                ),
                Shelf(
                  itemCount: albums.length,
                  itemBuilder: (context, i) => CoverCard(
                    track: albums[i].cover,
                    title: albums[i].name,
                    subtitle: countLabel(albums[i].tracks.length),
                    onTap: () => nav.openAlbum(albums[i].name),
                    onPlay: () => app.playAll(albums[i].tracks),
                  ),
                ),
                const SectionHeader(
                  title: 'Músicas',
                  padding: EdgeInsets.fromLTRB(
                    _pagePadding,
                    24,
                    _pagePadding,
                    8,
                  ),
                ),
              ],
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
            : '${countLabel(tracks.length)} · ${_fmtTotal(total)}';
        final icon = switch (auto) {
          AutoList.favorites => Icons.favorite_rounded,
          AutoList.recentlyPlayed => Icons.history_rounded,
          AutoList.mostPlayed => Icons.trending_up_rounded,
          AutoList.recentlyAdded => Icons.new_releases_outlined,
          null => Icons.queue_music_rounded,
        };

        final hero = CollectionHero(
          eyebrow: _isAuto ? 'Lista automática' : 'Playlist',
          title: title,
          meta: summary,
          cover: (size) =>
              CollectionCover(tracks: tracks, size: size, icon: icon),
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
            if (!_isAuto) ...[
              AppButton(
                icon: Icons.add_rounded,
                label: 'Adicionar músicas',
                style: AppButtonStyle.outline,
                onPressed: () => showSongPickerDialog(context, playlist!.id),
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
                  style: context.tt.bodyMedium!.copyWith(color: Tone.textDim),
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
                  style: Type.title,
                ),
              ),
              AppButton(
                label: 'Remover da playlist',
                compact: true,
                style: AppButtonStyle.ghost,
                onPressed: onRemoveAll,
              ),
            ],
          ),
          const Text(
            'Os arquivos não estão na pasta Music. Se voltarem, as faixas reaparecem sozinhas.',
            style: Type.small,
          ),
          const SizedBox(height: 8),
          for (final k in keys)
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  const Icon(
                    Icons.music_off_outlined,
                    size: 18,
                    color: Tone.textMute,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _nameOf(k),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Tone.textDim),
                    ),
                  ),
                  IconAction(
                    tooltip: 'Remover da playlist',
                    size: 18,
                    dense: true,
                    icon: Icons.close_rounded,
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

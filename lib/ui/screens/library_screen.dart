import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../data/collections.dart';
import '../../design/design.dart';
import '../../downloads/download_sheet.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/cards.dart';
import '../widgets/library_gate.dart';
import '../widgets/track_row.dart';
import 'collection_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.view});

  /// Aba aberta (0 músicas, 1 álbuns, 2 artistas). Compartilhada com o shell
  /// para que "Ver tudo" da tela inicial caia na aba certa.
  final ValueNotifier<int>? view;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final ValueNotifier<int> _view = widget.view ?? ValueNotifier(0);

  @override
  void dispose() {
    if (widget.view == null) _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([app, _view]),
        builder: (context, _) {
          final view = _view.value;
          return ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(gut, Sp.x4, gut - 8, Sp.x4),
                  child: ScreenHeader(
                    eyebrow: app.tracks.isEmpty
                        ? 'Pasta Music'
                        : countLabel(app.tracks.length),
                    title: 'Biblioteca',
                    actions: [
                      if (view == 0)
                        PopupMenuButton<SortMode>(
                          tooltip: 'Ordenar',
                          icon: const Icon(Icons.swap_vert_rounded),
                          initialValue: app.sort,
                          onSelected: app.setSort,
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: SortMode.title,
                              child: Text('Por título'),
                            ),
                            PopupMenuItem(
                              value: SortMode.artist,
                              child: Text('Por artista'),
                            ),
                            PopupMenuItem(
                              value: SortMode.album,
                              child: Text('Por álbum'),
                            ),
                          ],
                        ),
                      if (app.downloads != null)
                        IconAction(
                          tooltip: 'Baixar para ouvir offline',
                          icon: Icons.download_rounded,
                          color: Tone.text,
                          onPressed: () => openDownloadSheet(context, app),
                        ),
                      IconAction(
                        tooltip: 'Atualizar biblioteca',
                        icon: Icons.refresh_rounded,
                        color: Tone.text,
                        onPressed: app.status == LibraryStatus.loading
                            ? null
                            : () => app.scan(),
                      ),
                    ],
                  ),
                ),
                if (app.tracks.isNotEmpty) ...[
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: gut),
                    child: SearchField(
                      hint: 'Buscar título, artista ou álbum',
                      onChanged: app.setQuery,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(gut, Sp.x3, gut, Sp.x2),
                    child: SegmentedTabs(
                      labels: const ['Músicas', 'Álbuns', 'Artistas'],
                      selected: view,
                      onChanged: (i) => _view.value = i,
                    ),
                  ),
                ],
                Expanded(
                  child: LibraryGate(
                    app: app,
                    builder: (context) => AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      switchInCurve: Motion.out,
                      child: KeyedSubtree(
                        key: ValueKey(view),
                        child: _list(context, app, view, gut),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _list(BuildContext context, AppController app, int view, double gut) {
    if (view == 1) return _groups(context, app, albums: true, gut: gut);
    if (view == 2) return _groups(context, app, albums: false, gut: gut);
    final visible = app.visible;
    final filtered = app.query.isNotEmpty || app.favoritesOnly;
    return RefreshIndicator(
      color: Tone.onAccent,
      backgroundColor: Tone.accent,
      onRefresh: () => app.scan(),
      child: TrackListView(
        tracks: visible,
        indexOf: app.sortKeyOf,
        header: Padding(
          padding: EdgeInsets.fromLTRB(gut, Sp.x2, gut, Sp.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Reproduzir',
                    compact: true,
                    onPressed: visible.isEmpty
                        ? null
                        : () => app.playAll(visible),
                  ),
                  AppButton(
                    icon: Icons.shuffle_rounded,
                    label: 'Aleatório',
                    compact: true,
                    style: AppButtonStyle.outline,
                    onPressed: visible.isEmpty
                        ? null
                        : () => app.playAll(visible, shuffle: true),
                  ),
                  FilterPill(
                    label: 'Favoritas',
                    iconOnly: true,
                    icon: Icons.favorite_border_rounded,
                    selectedIcon: Icons.favorite_rounded,
                    selected: app.favoritesOnly,
                    onChanged: app.setFavoritesOnly,
                  ),
                ],
              ),
              if (filtered) ...[
                const SizedBox(height: Sp.x4),
                Eyebrow('${visible.length} resultados'),
              ],
              if (visible.isEmpty && app.query.isEmpty && app.favoritesOnly)
                const Padding(
                  padding: EdgeInsets.only(top: Sp.x8),
                  child: Text(
                    'Você ainda não favoritou nenhuma música.',
                    style: Type.body,
                  ),
                ),
              if (visible.isEmpty && app.query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Sp.x8),
                  child: Text(
                    'Nada encontrado para "${app.query}".',
                    style: Type.body,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groups(
    BuildContext context,
    AppController app, {
    required bool albums,
    required double gut,
  }) {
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
    if (groups.isEmpty) {
      return StateMessage(
        icon: Icons.search_off_rounded,
        title: 'Nada encontrado',
        message: q.isEmpty
            ? 'Sua biblioteca está vazia.'
            : 'Nenhum resultado para "${app.query}".',
      );
    }
    if (albums) {
      return GridView.builder(
        padding: EdgeInsets.fromLTRB(gut - 6, Sp.x2, gut - 6, Sp.x6),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 210,
          mainAxisExtent: 248,
        ),
        itemCount: groups.length,
        itemBuilder: (context, i) => _albumCard(context, app, groups[i], i),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: Sp.x2, bottom: Sp.x6),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final g = groups[i];
        return ArtistRow(group: g, onTap: () => openArtist(context, g.name));
      },
    );
  }

  Widget _albumCard(
    BuildContext context,
    AppController app,
    TrackGroup g,
    int i,
  ) => CoverCard(
    track: g.cover,
    title: g.name,
    subtitle: '${g.subtitle} · ${countLabel(g.tracks.length)}',
    onTap: () => openAlbum(context, g.name),
    onPlay: () => app.playAll(g.tracks),
  );
}

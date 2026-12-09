import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/collections.dart';
import '../../data/music_scope.dart';
import '../../downloads/download_sheet.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/track_row.dart';
import 'collection_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _view = 0; // 0 músicas, 1 álbuns, 2 artistas

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 4, 0),
              child: Row(
                children: [
                  const LogoMark(size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Biblioteca', style: context.tt.headlineMedium),
                  ),
                  if (_view == 0)
                    PopupMenuButton<SortMode>(
                      tooltip: 'Ordenar',
                      icon: const Icon(Icons.sort_rounded),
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
                    IconButton(
                      tooltip: 'Baixar para ouvir offline',
                      icon: const Icon(Icons.download_rounded),
                      onPressed: () => openDownloadSheet(context, app),
                    ),
                  IconButton(
                    tooltip: 'Atualizar biblioteca',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: app.status == LibraryStatus.loading
                        ? null
                        : () => app.scan(),
                  ),
                ],
              ),
            ),
            if (app.tracks.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: _SearchField(app: app),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Músicas')),
                      ButtonSegment(value: 1, label: Text('Álbuns')),
                      ButtonSegment(value: 2, label: Text('Artistas')),
                    ],
                    selected: {_view},
                    onSelectionChanged: (s) => setState(() => _view = s.first),
                  ),
                ),
              ),
            ],
            Expanded(child: _body(context, app)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppController app) {
    switch (app.status) {
      case LibraryStatus.loading:
        if (app.tracks.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        return _list(context, app);
      case LibraryStatus.denied:
        return StateMessage(
          icon: Icons.lock_outline_rounded,
          title: 'Permita o acesso ao áudio',
          message:
              'O RESONANCE precisa dessa permissão para listar as músicas. '
              'Ele só usa a pasta $musicDisplayPath e suas subpastas.',
          actions: [
            FilledButton(
              onPressed: () => app.scan(requestPermission: true),
              child: const Text('Permitir acesso'),
            ),
            OutlinedButton(
              onPressed: app.source.openAppSettings,
              child: const Text('Abrir ajustes'),
            ),
          ],
        );
      case LibraryStatus.error:
        return StateMessage(
          icon: Icons.error_outline_rounded,
          title: 'Não foi possível ler a pasta Music',
          message: app.errorMessage ?? 'Tente atualizar a biblioteca.',
          actions: [
            FilledButton(
              onPressed: () => app.scan(),
              child: const Text('Tentar de novo'),
            ),
          ],
        );
      case LibraryStatus.empty:
        return StateMessage(
          icon: Icons.folder_open_rounded,
          title: 'Nenhuma música em Music',
          message:
              'Copie seus arquivos de áudio para $musicDisplayPath (subpastas valem) e atualize.',
          actions: [
            FilledButton(
              onPressed: () => app.scan(),
              child: const Text('Atualizar biblioteca'),
            ),
          ],
        );
      case LibraryStatus.ready:
        return _list(context, app);
    }
  }

  Widget _list(BuildContext context, AppController app) {
    if (_view == 1) return _groups(context, app, albums: true);
    if (_view == 2) return _groups(context, app, albums: false);
    final c = context.rt;
    final visible = app.visible;
    final filtered = app.query.isNotEmpty || app.favoritesOnly;
    return RefreshIndicator(
      color: c.inverse,
      backgroundColor: c.text,
      onRefresh: () => app.scan(),
      child: TrackListView(
        tracks: visible,
        indexOf: app.sortKeyOf,
        header: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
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
                ],
              ),
              const SizedBox(height: 12),
              Text(
                filtered
                    ? '${visible.length} resultados'
                    : '${visible.length} músicas',
                style: context.tt.labelMedium,
              ),
              if (visible.isEmpty && app.query.isEmpty && app.favoritesOnly)
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Text(
                    'Você ainda não favoritou nenhuma música.',
                    style: context.tt.bodyMedium,
                  ),
                ),
              if (visible.isEmpty && app.query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Text(
                    'Nada encontrado para "${app.query}".',
                    style: context.tt.bodyMedium,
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
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200,
          childAspectRatio: 0.78,
        ),
        itemCount: groups.length,
        itemBuilder: (context, i) => _GroupTile(
          group: groups[i],
          onTap: () => openAlbum(context, groups[i].name),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final g = groups[i];
        final n = g.tracks.length;
        return ListTile(
          minTileHeight: 68,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: CoverArt(track: g.cover, size: 48, cut: 9),
          title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${g.subtitle} · $n ${n == 1 ? 'música' : 'músicas'}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openArtist(context, g.name),
        );
      },
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group, required this.onTap});
  final TrackGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = group.tracks.length;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, box) =>
                  CoverArt(track: group.cover, size: box.maxWidth, cut: 20),
            ),
            const SizedBox(height: 8),
            Text(
              group.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.titleSmall,
            ),
            Text(
              '${group.subtitle} · $n ${n == 1 ? 'música' : 'músicas'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return DecoratedBox(
      decoration: ShapeDecoration(color: c.surface, shape: c.cut(14)),
      child: TextField(
        onChanged: app.setQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Buscar título, artista ou álbum',
          prefixIcon: Icon(Icons.search_rounded, color: c.textDim),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }
}

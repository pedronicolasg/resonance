import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../ui/widgets/track_sheets.dart';
import 'desktop_nav.dart';

/// Navegação lateral: biblioteca, coleção (listas automáticas), playlists e ajustes.
/// Músicas arrastadas da lista podem ser soltas sobre uma playlist.
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key});

  static const width = 256.0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final c = context.rt;
    final route = nav.current;
    return Container(
      width: width,
      color: c.surface,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                children: [
                  _NavItem(
                    icon: Icons.music_note_rounded,
                    label: 'Músicas',
                    count: app.tracks.length,
                    selected: route.page == DesktopPage.songs,
                    onTap: () => nav.go(DesktopRoute.songs),
                  ),
                  _NavItem(
                    icon: Icons.album_rounded,
                    label: 'Álbuns',
                    selected:
                        route.page == DesktopPage.albums ||
                        route.page == DesktopPage.album,
                    onTap: () => nav.go(DesktopRoute.albums),
                  ),
                  _NavItem(
                    icon: Icons.person_rounded,
                    label: 'Artistas',
                    selected:
                        route.page == DesktopPage.artists ||
                        route.page == DesktopPage.artist,
                    onTap: () => nav.go(DesktopRoute.artists),
                  ),
                  const _GroupLabel('Coleção'),
                  for (final (list, icon) in const [
                    (AutoList.favorites, Icons.favorite_rounded),
                    (AutoList.recentlyPlayed, Icons.history_rounded),
                    (AutoList.mostPlayed, Icons.trending_up_rounded),
                    (AutoList.recentlyAdded, Icons.new_releases_outlined),
                  ])
                    _NavItem(
                      icon: icon,
                      label: AppController.autoTitle(list),
                      selected:
                          route.page == DesktopPage.auto && route.auto == list,
                      onTap: () => nav.go(DesktopRoute.autoList(list)),
                    ),
                  _GroupLabel(
                    'Playlists',
                    trailing: IconButton(
                      tooltip: 'Nova playlist',
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_rounded),
                      onPressed: () => _create(context, app, nav),
                    ),
                  ),
                  if (app.playlists.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                      child: Text(
                        'Crie uma playlist ou arraste músicas para cá.',
                        style: context.dimStyle,
                      ),
                    ),
                  for (final p in app.playlists) _PlaylistItem(playlist: p),
                ],
              ),
            ),
            Container(height: 1, color: c.outline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _NavItem(
                icon: Icons.tune_rounded,
                label: 'Ajustes',
                selected: route.page == DesktopPage.settings,
                onTap: () => nav.go(DesktopRoute.settings),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _create(
    BuildContext context,
    AppController app,
    DesktopNav nav,
  ) async {
    final name = await promptName(
      context,
      title: 'Nova playlist',
      action: 'Criar',
    );
    if (name == null) return;
    final p = await app.createPlaylist(name);
    nav.go(DesktopRoute.playlist(p.id));
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, top: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: context.tt.titleSmall!.copyWith(
                  color: context.rt.textDim,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Item de navegação. Selecionado = bloco cheio com chanfros, como o botão de tocar.
class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.highlight = false,
    this.onSecondary,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  /// Algo está sendo arrastado sobre o item.
  final bool highlight;
  final void Function(Offset globalPosition)? onSecondary;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final sel = widget.selected;
    final lit = widget.highlight;
    final fg = sel ? c.inverse : c.text;
    final bg = sel
        ? c.text
        : lit
        ? c.surfaceHigh
        : _hover
        ? c.surfaceHigh.withValues(alpha: 0.7)
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: sel,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onSecondaryTapUp: widget.onSecondary == null
                ? null
                : (d) => widget.onSecondary!(d.globalPosition),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: ShapeDecoration(
                color: bg,
                shape: BeveledRectangleBorder(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(10),
                    bottomRight: Radius.circular(10),
                  ),
                  side: lit
                      ? BorderSide(color: c.text, width: 1.2)
                      : BorderSide.none,
                ),
              ),
              child: Row(
                children: [
                  Icon(widget.icon, size: 20, color: fg),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tt.titleSmall!.copyWith(
                        color: fg,
                        fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.count != null)
                    Text(
                      '${widget.count}',
                      style: context.tt.labelMedium!.copyWith(
                        color: sel ? c.inverse : c.textDim,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Playlist na lateral: recebe músicas arrastadas; botão direito renomeia ou exclui.
class _PlaylistItem extends StatelessWidget {
  const _PlaylistItem({required this.playlist});
  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final route = nav.current;
    final selected =
        route.page == DesktopPage.playlist && route.name == playlist.id;
    return DragTarget<List<String>>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) async {
        final added = await app.addToPlaylist(playlist.id, d.data);
        if (!context.mounted) return;
        showMessage(
          context,
          added == 0
              ? 'Já estava em ${playlist.name}'
              : '$added ${added == 1 ? 'música adicionada' : 'músicas adicionadas'} a ${playlist.name}',
        );
      },
      builder: (context, candidate, _) => _NavItem(
        icon: Icons.queue_music_rounded,
        label: playlist.name,
        count: app.tracksOf(playlist).length,
        selected: selected,
        highlight: candidate.isNotEmpty,
        onTap: () => nav.go(DesktopRoute.playlist(playlist.id)),
        onSecondary: (pos) => _menu(context, app, nav, pos),
      ),
    );
  }

  Future<void> _menu(
    BuildContext context,
    AppController app,
    DesktopNav nav,
    Offset pos,
  ) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: const [
        PopupMenuItem(value: 'play', child: Text('Reproduzir')),
        PopupMenuItem(value: 'rename', child: Text('Renomear')),
        PopupMenuItem(value: 'delete', child: Text('Excluir playlist')),
      ],
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'play':
        await app.playAll(app.tracksOf(playlist));
      case 'rename':
        final name = await promptName(
          context,
          title: 'Renomear playlist',
          action: 'Salvar',
          initial: playlist.name,
        );
        if (name != null) await app.renamePlaylist(playlist.id, name);
      case 'delete':
        await confirmDeletePlaylist(context, app, nav, playlist);
    }
  }
}

/// Confirma e exclui a playlist; se ela estava aberta, volta para Músicas.
Future<void> confirmDeletePlaylist(
  BuildContext context,
  AppController app,
  DesktopNav nav,
  Playlist p,
) async {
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
  if (ok != true) return;
  await app.deletePlaylist(p.id);
  final cur = nav.current;
  if (cur.page == DesktopPage.playlist && cur.name == p.id) {
    nav.replaceCurrent(DesktopRoute.songs);
  }
}

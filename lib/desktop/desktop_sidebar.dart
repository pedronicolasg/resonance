import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../ui/widgets/collection_hero.dart';
import '../ui/widgets/track_sheets.dart';
import 'desktop_nav.dart';

/// Navegação lateral: início, biblioteca, coleção (listas automáticas), playlists
/// e ajustes. Músicas arrastadas da lista podem ser soltas sobre uma playlist.
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key, this.width = defaultWidth});

  static const defaultWidth = 248.0;
  static const compactWidth = 72.0;

  final double width;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final compact = width < 120;
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final route = nav.current;
        return Container(
          width: width,
          decoration: const BoxDecoration(
            color: Tone.s1,
            border: Border(right: BorderSide(color: Tone.lineSoft)),
          ),
          child: ListenableBuilder(
            listenable: app,
            builder: (context, _) => Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 10 : 12,
                      Sp.x4,
                      compact ? 10 : 12,
                      Sp.x3,
                    ),
                    children: [
                      _NavItem(
                        icon: Icons.home_outlined,
                        selectedIcon: Icons.home_rounded,
                        label: 'Início',
                        compact: compact,
                        selected: route.page == DesktopPage.home,
                        onTap: () => nav.go(DesktopRoute.home),
                      ),
                      _NavItem(
                        icon: Icons.music_note_outlined,
                        selectedIcon: Icons.music_note_rounded,
                        label: 'Músicas',
                        compact: compact,
                        count: app.tracks.length,
                        selected: route.page == DesktopPage.songs,
                        onTap: () => nav.go(DesktopRoute.songs),
                      ),
                      _NavItem(
                        icon: Icons.album_outlined,
                        selectedIcon: Icons.album_rounded,
                        label: 'Álbuns',
                        compact: compact,
                        selected:
                            route.page == DesktopPage.albums ||
                            route.page == DesktopPage.album,
                        onTap: () => nav.go(DesktopRoute.albums),
                      ),
                      _NavItem(
                        icon: Icons.person_outline_rounded,
                        selectedIcon: Icons.person_rounded,
                        label: 'Artistas',
                        compact: compact,
                        selected:
                            route.page == DesktopPage.artists ||
                            route.page == DesktopPage.artist,
                        onTap: () => nav.go(DesktopRoute.artists),
                      ),
                      _GroupLabel('Coleção', compact: compact),
                      for (final (list, icon) in const [
                        (AutoList.favorites, Icons.favorite_rounded),
                        (AutoList.recentlyPlayed, Icons.history_rounded),
                        (AutoList.mostPlayed, Icons.trending_up_rounded),
                        (AutoList.recentlyAdded, Icons.new_releases_outlined),
                      ])
                        _NavItem(
                          icon: icon,
                          label: AppController.autoTitle(list),
                          compact: compact,
                          selected:
                              route.page == DesktopPage.auto &&
                              route.auto == list,
                          onTap: () => nav.go(DesktopRoute.autoList(list)),
                        ),
                      _GroupLabel(
                        'Playlists',
                        compact: compact,
                        trailing: IconAction(
                          tooltip: 'Nova playlist',
                          size: 18,
                          dense: true,
                          color: Tone.text,
                          icon: Icons.add_rounded,
                          onPressed: () => _create(context, app, nav),
                        ),
                      ),
                      if (app.playlists.isEmpty && !compact)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(12, 4, 12, 0),
                          child: Text(
                            'Crie uma playlist ou arraste músicas para cá.',
                            style: Type.small,
                          ),
                        ),
                      for (final p in app.playlists)
                        _PlaylistItem(playlist: p, compact: compact),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: EdgeInsets.all(compact ? 10 : 12),
                  child: _NavItem(
                    icon: Icons.settings_outlined,
                    selectedIcon: Icons.settings_rounded,
                    label: 'Ajustes',
                    compact: compact,
                    selected: route.page == DesktopPage.settings,
                    onTap: () => nav.go(DesktopRoute.settings),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
  const _GroupLabel(this.text, {this.trailing, this.compact = false});
  final String text;
  final Widget? trailing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: Sp.x3, horizontal: Sp.x2),
        child: Divider(),
      );
    }
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, top: 12),
        child: Row(
          children: [
            Expanded(child: Eyebrow(text)),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Item de navegação. Selecionado = fundo elevado e o traço inclinado violeta.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedIcon,
    this.count,
    this.highlight = false,
    this.onSecondary,
    this.compact = false,
    this.leading,
  });

  /// Substitui o ícone (capa da playlist, por exemplo).
  final Widget? leading;
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  final bool compact;

  /// Algo está sendo arrastado sobre o item.
  final bool highlight;
  final void Function(Offset globalPosition)? onSecondary;

  @override
  Widget build(BuildContext context) {
    final sel = selected;
    final body = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Pressable(
        onTap: onTap,
        onSecondaryTap: null,
        selected: sel,
        semanticLabel: label,
        scale: 0.98,
        builder: (context, st) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapUp: onSecondary == null
              ? null
              : (d) => onSecondary!(d.globalPosition),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 10),
            decoration: ShapeDecoration(
              color: sel
                  ? Tone.s3
                  : (highlight
                        ? Tone.accentSoft(0.14)
                        : (st.hovered ? Tone.white(0.05) : Colors.transparent)),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(Rad.sm),
                side: highlight
                    ? const BorderSide(color: Tone.accent)
                    : BorderSide.none,
              ),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (sel)
                  Positioned(
                    left: -4,
                    child: Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Tone.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    leading ??
                        Icon(
                          sel ? (selectedIcon ?? icon) : icon,
                          size: 20,
                          color: sel ? Tone.text : Tone.textDim,
                        ),
                    if (!compact) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Type.title.copyWith(
                            fontSize: 14,
                            fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                            color: sel ? Tone.text : Tone.textDim,
                          ),
                        ),
                      ),
                      if (count != null) Text('$count', style: Type.mono),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return compact ? Tooltip(message: label, child: body) : body;
  }
}

/// Playlist na lateral: recebe músicas arrastadas; botão direito renomeia ou exclui.
class _PlaylistItem extends StatelessWidget {
  const _PlaylistItem({required this.playlist, this.compact = false});
  final Playlist playlist;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final route = nav.current;
    final selected =
        route.page == DesktopPage.playlist && route.name == playlist.id;
    final tracks = app.tracksOf(playlist);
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
        // As capas das primeiras músicas, como no celular (playlist vazia: o ícone).
        leading: tracks.isEmpty
            ? null
            : CollectionCover(tracks: tracks, size: 28, radius: 7),
        label: playlist.name,
        compact: compact,
        count: tracks.length,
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
      items: [
        menuItem('play', 'Reproduzir', Icons.play_arrow_rounded),
        menuItem('rename', 'Renomear', Icons.edit_outlined),
        menuItem('delete', 'Excluir playlist', Icons.delete_outline_rounded),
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
  final ok = await showConfirm(
    context,
    title: 'Excluir playlist?',
    message:
        '"${p.name}" será removida. As músicas continuam na sua pasta Music.',
    action: 'Excluir',
  );
  if (!ok) return;
  await app.deletePlaylist(p.id);
  final cur = nav.current;
  if (cur.page == DesktopPage.playlist && cur.name == p.id) {
    nav.replaceCurrent(DesktopRoute.songs);
  }
}

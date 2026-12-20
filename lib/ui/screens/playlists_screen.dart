import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/cards.dart';
import '../widgets/collection_hero.dart';
import '../widgets/track_sheets.dart';
import 'playlist_screen.dart';

const _autoLists = [
  (AutoList.favorites, Icons.favorite_rounded),
  (AutoList.recentlyPlayed, Icons.history_rounded),
  (AutoList.mostPlayed, Icons.trending_up_rounded),
  (AutoList.recentlyAdded, Icons.new_releases_outlined),
];

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  Future<void> _create(BuildContext context, AppController app) async {
    final name = await promptName(
      context,
      title: 'Nova playlist',
      action: 'Criar',
    );
    if (name == null || !context.mounted) return;
    final p = await app.createPlaylist(name);
    if (context.mounted) openPlaylist(context, p.id);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ContentWidth(
          max: 960,
          child: ListView(
            padding: const EdgeInsets.only(bottom: Sp.x6),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(gut, Sp.x4, gut, Sp.x4),
                child: ScreenHeader(
                  eyebrow: app.playlists.isEmpty
                      ? 'Coleções'
                      : '${app.playlists.length} ${app.playlists.length == 1 ? 'playlist' : 'playlists'}',
                  title: 'Playlists',
                  actions: [
                    AppButton(
                      icon: Icons.add_rounded,
                      label: 'Nova playlist',
                      compact: true,
                      onPressed: () => _create(context, app),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: gut),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final cols = box.maxWidth >= 640 ? 4 : 2;
                    const gap = 10.0;
                    final w = (box.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (var i = 0; i < _autoLists.length; i++)
                          SizedBox(
                            width: w,
                            child: Reveal(
                              index: i,
                              child: _AutoTile(
                                title: AppController.autoTitle(
                                  _autoLists[i].$1,
                                ),
                                icon: _autoLists[i].$2,
                                count: app.autoTracks(_autoLists[i].$1).length,
                                onTap: () =>
                                    openAuto(context, _autoLists[i].$1),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (app.playlists.isNotEmpty)
                SectionHeader(
                  title: 'Suas playlists',
                  padding: EdgeInsets.fromLTRB(gut, Sp.x8, gut, Sp.x2),
                ),
              for (final (i, p) in app.playlists.indexed)
                Reveal(
                  index: i,
                  dy: 0,
                  child: _PlaylistRow(
                    title: p.name,
                    tracks: app.tracksOf(p),
                    onTap: () => openPlaylist(context, p.id),
                  ),
                ),
              if (app.playlists.isEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(gut, Sp.x8, gut, 0),
                  child: Panel(
                    padding: const EdgeInsets.all(Sp.x5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.queue_music_rounded, size: 28),
                        const SizedBox(height: Sp.x3),
                        const Text('Nenhuma playlist ainda', style: Type.h3),
                        const SizedBox(height: 6),
                        const Text(
                          'Crie playlists com as músicas da sua biblioteca. Elas ficam salvas só neste aparelho.',
                          style: Type.small,
                        ),
                        const SizedBox(height: Sp.x4),
                        AppButton(
                          label: 'Criar a primeira',
                          style: AppButtonStyle.outline,
                          compact: true,
                          onPressed: () => _create(context, app),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AutoTile extends StatelessWidget {
  const _AutoTile({
    required this.title,
    required this.icon,
    required this.count,
    required this.onTap,
  });
  final String title;
  final IconData icon;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: '$title, ${countLabel(count)}',
      focusRadius: Rad.lg,
      scale: 0.97,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(Sp.x4),
        decoration: ShapeDecoration(
          color: st.hovered ? Tone.s3 : Tone.s2,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Rad.lg),
            side: BorderSide(color: st.hovered ? Tone.lineStrong : Tone.line),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: count > 0 ? Tone.accent : Tone.textDim),
            const SizedBox(height: Sp.x4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Type.title.copyWith(fontSize: 15, height: 1.2),
                ),
                const SizedBox(height: 2),
                Text(countLabel(count), style: Type.small),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.title,
    required this.tracks,
    required this.onTap,
  });
  final String title;
  final List<Track> tracks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return Pressable(
      onTap: onTap,
      semanticLabel: '$title, ${countLabel(tracks.length)}',
      scale: 0.985,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        margin: EdgeInsets.symmetric(horizontal: gut - 12, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: Sp.x3, vertical: 8),
        constraints: const BoxConstraints(minHeight: 72),
        decoration: ShapeDecoration(
          color: st.hovered ? Tone.white(0.05) : Colors.transparent,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Rad.md),
          ),
        ),
        child: Row(
          children: [
            CollectionCover(
              tracks: tracks,
              size: 56,
              radius: 12,
              icon: Icons.queue_music_rounded,
            ),
            const SizedBox(width: Sp.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.title,
                  ),
                  const SizedBox(height: 2),
                  Text(countLabel(tracks.length), style: Type.small),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Tone.textMute),
          ],
        ),
      ),
    );
  }
}

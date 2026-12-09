import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/track_sheets.dart';
import 'playlist_screen.dart';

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
    final c = context.rt;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => Stack(
          children: [
            ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Text('Playlists', style: context.tt.headlineMedium),
                ),
                for (final (list, icon) in const [
                  (AutoList.favorites, Icons.favorite_rounded),
                  (AutoList.recentlyPlayed, Icons.history_rounded),
                  (AutoList.mostPlayed, Icons.trending_up_rounded),
                  (AutoList.recentlyAdded, Icons.new_releases_outlined),
                ])
                  _PlaylistRow(
                    title: AppController.autoTitle(list),
                    count: app.autoTracks(list).length,
                    coverKey: app.autoTracks(list, limit: 1).isEmpty
                        ? null
                        : app.autoTracks(list, limit: 1).first.key,
                    icon: icon,
                    onTap: () => openAuto(context, list),
                  ),
                if (app.playlists.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                    child: Text(
                      'Suas playlists',
                      style: context.tt.titleMedium!.copyWith(color: c.textDim),
                    ),
                  ),
                for (final p in app.playlists)
                  _PlaylistRow(
                    title: p.name,
                    count: app.tracksOf(p).length,
                    coverKey: app.tracksOf(p).isEmpty
                        ? null
                        : app.tracksOf(p).first.key,
                    onTap: () => openPlaylist(context, p.id),
                  ),
                if (app.playlists.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Text(
                      'Crie playlists com as músicas da sua biblioteca. Elas ficam salvas só neste aparelho.',
                      style: context.tt.bodyMedium!.copyWith(color: c.textDim),
                    ),
                  ),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                onPressed: () => _create(context, app),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Nova playlist'),
              ),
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
    required this.count,
    required this.onTap,
    this.coverKey,
    this.icon,
  });
  final String title;
  final int count;
  final String? coverKey;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.rt;
    final cover = coverKey == null ? null : app.trackByKey(coverKey!);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                CoverArt(track: cover, size: 56, cut: 12),
                if (icon != null && cover == null)
                  Icon(icon, color: c.text, size: 24),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count == 1 ? '1 música' : '$count músicas',
                    style: context.tt.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.textDim),
          ],
        ),
      ),
    );
  }
}

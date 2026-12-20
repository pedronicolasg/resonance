import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/cards.dart';
import '../widgets/library_gate.dart';
import '../widgets/media.dart';
import '../widgets/track_row.dart';
import 'collection_screen.dart';
import 'playlist_screen.dart';

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 5) return 'Boa madrugada';
  if (h < 12) return 'Bom dia';
  if (h < 18) return 'Boa tarde';
  return 'Boa noite';
}

/// Início: atalhos para o que o usuário ouviu, favoritou e adicionou, montados
/// só com dados reais da biblioteca e do histórico de reprodução.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenLibrary});

  /// Abre a Biblioteca numa aba (1 álbuns, 2 artistas).
  final ValueChanged<int>? onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => LibraryGate(
          app: app,
          builder: (context) => HomeContent(
            app: app,
            onOpenAlbum: (n) => openAlbum(context, n),
            onOpenArtist: (n) => openArtist(context, n),
            onOpenAuto: (l) => openAuto(context, l),
            onOpenLibrary: onOpenLibrary,
          ),
        ),
      ),
    );
  }
}

/// Conteúdo do Início, independente de como a navegação é feita (celular ou
/// computador): quem o usa informa para onde cada atalho leva.
class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    required this.app,
    required this.onOpenAlbum,
    required this.onOpenArtist,
    required this.onOpenAuto,
    this.onOpenLibrary,
  });
  final AppController app;
  final ValueChanged<String> onOpenAlbum;
  final ValueChanged<String> onOpenArtist;
  final ValueChanged<AutoList> onOpenAuto;
  final ValueChanged<int>? onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    final recent = app.autoTracks(AutoList.recentlyPlayed, limit: 12);
    final top = app.autoTracks(AutoList.mostPlayed, limit: 5);
    final added = app.autoTracks(AutoList.recentlyAdded, limit: 12);
    final favs = app.autoTracks(AutoList.favorites, limit: 12);
    final albums = app.albums;
    final artists = app.artists;

    Widget section(String title, Widget body, {VoidCallback? onAll}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          action: onAll == null ? null : 'Ver tudo',
          onAction: onAll,
          padding: EdgeInsets.fromLTRB(gut, Sp.x8, gut - 8, Sp.x2),
        ),
        body,
      ],
    );

    Widget trackShelf(List<Track> list) => Shelf(
      itemCount: list.length,
      itemBuilder: (context, i) => CoverCard(
        track: list[i],
        title: list[i].title,
        subtitle: list[i].artist,
        onTap: () => app.playList(list, i),
      ),
    );

    return ContentWidth(
      child: ListView(
        padding: const EdgeInsets.only(bottom: Sp.x8),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(gut, Sp.x4, gut, Sp.x5),
            child: ScreenHeader(
              eyebrow: 'RESONANCE · ${countLabel(app.tracks.length)}',
              title: greeting(),
              leading: const LogoMark(size: 36),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gut),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                AppButton(
                  icon: Icons.shuffle_rounded,
                  label: 'Tudo em aleatório',
                  onPressed: app.tracks.isEmpty
                      ? null
                      : () => app.playAll(app.tracks, shuffle: true),
                ),
                if (recent.isNotEmpty)
                  AppButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Continuar',
                    style: AppButtonStyle.outline,
                    onPressed: () => app.playList(recent, 0),
                  ),
              ],
            ),
          ),
          if (recent.isNotEmpty)
            section(
              'Ouvidas recentemente',
              trackShelf(recent),
              onAll: () => onOpenAuto(AutoList.recentlyPlayed),
            ),
          if (top.isNotEmpty)
            section(
              'Mais tocadas',
              NowPlayingKey(
                builder: (context, currentKey, playing) => Column(
                  children: [
                    for (final (i, t) in top.indexed)
                      TrackRow(
                        track: t,
                        number: i + 1,
                        isCurrent: t.key == currentKey,
                        isPlaying: t.key == currentKey && playing,
                        onTap: () => app.playList(top, i),
                      ),
                  ],
                ),
              ),
              onAll: () => onOpenAuto(AutoList.mostPlayed),
            ),
          if (added.isNotEmpty)
            section(
              'Adicionadas recentemente',
              trackShelf(added),
              onAll: () => onOpenAuto(AutoList.recentlyAdded),
            ),
          if (favs.isNotEmpty)
            section(
              'Favoritas',
              trackShelf(favs),
              onAll: () => onOpenAuto(AutoList.favorites),
            ),
          if (albums.isNotEmpty)
            section(
              'Álbuns',
              Shelf(
                itemCount: albums.length.clamp(0, 14),
                itemBuilder: (context, i) => CoverCard(
                  track: albums[i].cover,
                  title: albums[i].name,
                  subtitle: albums[i].subtitle,
                  onTap: () => onOpenAlbum(albums[i].name),
                ),
              ),
              onAll: onOpenLibrary == null ? null : () => onOpenLibrary!(1),
            ),
          if (artists.isNotEmpty)
            section(
              'Artistas',
              Shelf(
                itemCount: artists.length.clamp(0, 14),
                itemBuilder: (context, i) => CoverCard(
                  round: true,
                  track: artists[i].cover,
                  title: artists[i].name,
                  subtitle: artists[i].subtitle,
                  onTap: () => onOpenArtist(artists[i].name),
                ),
              ),
              onAll: onOpenLibrary == null ? null : () => onOpenLibrary!(2),
            ),
        ],
      ),
    );
  }
}

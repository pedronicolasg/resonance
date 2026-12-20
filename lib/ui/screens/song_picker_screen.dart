import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../shell/shell_nav.dart';
import '../widgets/detail_bar.dart';
import '../widgets/media.dart';
import '../widgets/track_row.dart' show SelectMark;

void openSongPicker(BuildContext context, String playlistId) {
  ShellNav.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SongPickerScreen(playlistId: playlistId),
    ),
  );
}

/// Escolhe várias músicas da biblioteca (apenas as de Music) para uma playlist.
class SongPickerScreen extends StatefulWidget {
  const SongPickerScreen({super.key, required this.playlistId});
  final String playlistId;

  @override
  State<SongPickerScreen> createState() => _SongPickerScreenState();
}

class _SongPickerScreenState extends State<SongPickerScreen> {
  final Set<String> _selected = {};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final playlist = app.playlistById(widget.playlistId);
    final existing = playlist?.keys.toSet() ?? <String>{};
    final q = foldText(_query.trim());
    final list = [
      for (final t in app.tracks)
        if (q.isEmpty ||
            foldText(t.title).contains(q) ||
            foldText(t.artist).contains(q) ||
            foldText(t.album).contains(q))
          t,
    ]..sort((a, b) => foldText(a.title).compareTo(foldText(b.title)));

    return Scaffold(
      appBar: detailBar(
        context,
        title: playlist == null
            ? 'Adicionar músicas'
            : 'Adicionar a ${playlist.name}',
      ),
      body: ContentWidth(
        max: 760,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x5, 0, Sp.x5, Sp.x2),
              child: SearchField(
                hint: 'Buscar',
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final t = list[i];
                  final already = existing.contains(t.key);
                  final on = already || _selected.contains(t.key);
                  return Opacity(
                    opacity: already ? 0.5 : 1,
                    child: Pressable(
                      onTap: already
                          ? null
                          : () => setState(
                              () => on
                                  ? _selected.remove(t.key)
                                  : _selected.add(t.key),
                            ),
                      selected: on,
                      scale: 0.985,
                      builder: (context, st) => AnimatedContainer(
                        duration: Motion.of(context, Motion.fast),
                        margin: const EdgeInsets.symmetric(
                          horizontal: Sp.x2,
                          vertical: 1,
                        ),
                        padding: const EdgeInsets.fromLTRB(
                          Sp.x2,
                          Sp.x2,
                          Sp.x4,
                          Sp.x2,
                        ),
                        constraints: const BoxConstraints(minHeight: 62),
                        decoration: ShapeDecoration(
                          color: _selected.contains(t.key)
                              ? Tone.accentSoft(0.12)
                              : (st.hovered
                                    ? Tone.white(0.05)
                                    : Colors.transparent),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(Rad.md),
                          ),
                        ),
                        child: Row(
                          children: [
                            CoverArt(track: t, size: 48, radius: 10),
                            const SizedBox(width: Sp.x3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Type.title.copyWith(fontSize: 15.5),
                                  ),
                                  Text(
                                    already ? 'Já está na playlist' : t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Type.small,
                                  ),
                                ],
                              ),
                            ),
                            SelectMark(selected: on),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Sp.x4),
          child: AppButton(
            expand: true,
            onPressed: _selected.isEmpty
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await app.addToPlaylist(widget.playlistId, _selected);
                    nav.pop();
                  },
            label: _selected.isEmpty
                ? 'Selecione músicas'
                : 'Adicionar ${_selected.length} ${_selected.length == 1 ? 'música' : 'músicas'}',
          ),
        ),
      ),
    );
  }
}

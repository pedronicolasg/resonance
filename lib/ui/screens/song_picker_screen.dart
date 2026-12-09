import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

void openSongPicker(BuildContext context, String playlistId) {
  Navigator.of(context).push(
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
    final c = context.rt;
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
      appBar: AppBar(
        title: Text(
          playlist == null
              ? 'Adicionar músicas'
              : 'Adicionar a ${playlist.name}',
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: DecoratedBox(
              decoration: ShapeDecoration(color: c.surface, shape: c.cut(14)),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Buscar',
                  prefixIcon: Icon(Icons.search_rounded, color: c.textDim),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final t = list[i];
                final already = existing.contains(t.key);
                final on = already || _selected.contains(t.key);
                return InkWell(
                  onTap: already
                      ? null
                      : () => setState(
                          () => on
                              ? _selected.remove(t.key)
                              : _selected.add(t.key),
                        ),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        CoverArt(track: t, size: 48, cut: 9),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tt.titleMedium,
                              ),
                              Text(
                                already ? 'Já está na playlist' : t.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tt.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Checkbox(
                          value: on,
                          onChanged: already
                              ? null
                              : (v) => setState(
                                  () => v == true
                                      ? _selected.add(t.key)
                                      : _selected.remove(t.key),
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _selected.isEmpty
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await app.addToPlaylist(widget.playlistId, _selected);
                    nav.pop();
                  },
            child: Text(
              _selected.isEmpty
                  ? 'Selecione músicas'
                  : 'Adicionar ${_selected.length} ${_selected.length == 1 ? 'música' : 'músicas'}',
            ),
          ),
        ),
      ),
    );
  }
}

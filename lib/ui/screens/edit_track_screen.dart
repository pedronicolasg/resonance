import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/track.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

void openEditTrack(BuildContext context, Track track) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => EditTrackScreen(trackKey: track.key),
    ),
  );
}

class EditTrackScreen extends StatefulWidget {
  const EditTrackScreen({super.key, required this.trackKey});
  final String trackKey;

  @override
  State<EditTrackScreen> createState() => _EditTrackScreenState();
}

class _EditTrackScreenState extends State<EditTrackScreen> {
  late final AppController _app;
  late Track _base; // metadados originais lidos do arquivo
  late final Track _current;
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _album = TextEditingController();
  final _year = TextEditingController();
  final _number = TextEditingController();

  String? _cover; // capa em edição (caminho no armazenamento privado)
  final List<String> _picked = []; // capas escolhidas nesta sessão
  bool _saved = false;
  bool _busy = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _app = AppScope.of(context);
    _base = _app.baseOf(widget.trackKey)!;
    _current = _app.trackByKey(widget.trackKey) ?? _base;
    _title.text = _current.title;
    _artist.text = _current.artist;
    _album.text = _current.album;
    _year.text = _current.year > 0 ? '${_current.year}' : '';
    _number.text = _current.trackNumber > 0 ? '${_current.trackNumber}' : '';
    _cover = _current.coverPath;
  }

  @override
  void dispose() {
    // Descarta capas escolhidas e não salvas.
    for (final p in _picked) {
      if (!_saved || p != _cover) _app.deleteDraftFile(p);
    }
    for (final c in [_title, _artist, _album, _year, _number]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCover() async {
    setState(() => _busy = true);
    final path = await _app.source.pickCover(
      _app.newCoverFileName(widget.trackKey),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (path == null) return;
    _picked.add(path);
    setState(() => _cover = path);
  }

  TrackEdit _buildEdit() {
    String? diff(String text, String original) {
      final t = text.trim();
      return t.isEmpty || t == original ? null : t;
    }

    int? diffInt(String text, int original) {
      final v = int.tryParse(text.trim());
      return v == null || v <= 0 || v == original ? null : v;
    }

    return TrackEdit(
      title: diff(_title.text, _base.title),
      artist: diff(_artist.text, _base.artist),
      album: diff(_album.text, _base.album),
      year: diffInt(_year.text, _base.year),
      trackNumber: diffInt(_number.text, _base.trackNumber),
      // A capa original (faixas baixadas) não é edição: nunca pode ser apagada como tal.
      coverPath: _cover == _base.coverPath ? null : _cover,
    );
  }

  Future<void> _save() async {
    final nav = Navigator.of(context);
    await _app.saveEdit(widget.trackKey, _buildEdit());
    _saved = true;
    if (mounted) nav.pop();
  }

  Future<void> _restore() async {
    final nav = Navigator.of(context);
    await _app.resetEdit(widget.trackKey);
    _saved = true;
    _cover = null;
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    // Pré-visualização da capa em edição (copyWith não consegue limpar a capa).
    final shown = Track(
      id: _current.id,
      uri: _current.uri,
      displayName: _current.displayName,
      title: _current.title,
      artist: _current.artist,
      album: _album.text.isEmpty ? _current.album : _album.text,
      duration: _current.duration,
      relativePath: _current.relativePath,
      coverPath: _cover,
    );
    final hadEdit = _app.edits.containsKey(widget.trackKey);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar informações'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: const Text('Salvar'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(child: CoverArt(track: shown, size: 176, cut: 32)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickCover,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Escolher capa'),
              ),
              if (_cover != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() => _cover = null),
                  child: const Text('Remover capa'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Título'),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _artist,
            decoration: const InputDecoration(labelText: 'Artista'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _album,
            decoration: const InputDecoration(labelText: 'Álbum'),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _year,
                  decoration: const InputDecoration(labelText: 'Ano'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: TextField(
                  controller: _number,
                  decoration: const InputDecoration(labelText: 'Faixa nº'),
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text(_base.displayName, style: context.tt.titleSmall),
          const SizedBox(height: 2),
          Text(_base.relativePath, style: context.tt.bodySmall),
          const SizedBox(height: 12),
          Text(
            'As alterações valem dentro do RESONANCE (biblioteca, playlists, notificação e tela de bloqueio). '
            'O arquivo de áudio original não é modificado.',
            style: context.tt.bodySmall!.copyWith(color: c.textDim),
          ),
          if (hadEdit) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _restore,
                child: const Text('Restaurar informações originais'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

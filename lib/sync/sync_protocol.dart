/// Formato dos arquivos trocados entre o computador e o celular na sincronização
/// por USB (depuração USB / adb).
///
/// O computador nunca mexe no armazenamento privado do app: ele só lê e escreve
/// arquivos na pasta própria do app no armazenamento compartilhado
/// (`Android/data/<pacote>/files/sync`), que o adb alcança e o app lê sem permissão.
///
/// 1. O app exporta `phone_state.json` (revisão + playlists) sempre que as playlists mudam.
/// 2. O computador lê esse estado, envia as músicas que faltam e grava `incoming.json`.
/// 3. O app aplica `incoming.json`, grava `result.json` e exporta o novo estado.
library;

import '../data/models.dart';
import '../data/track.dart';

const syncFormat = 1;
const syncPackage = 'br.resonance.resonance';
const syncAction = 'br.resonance.action.SYNC';

/// Pasta compartilhada (relativa à raiz do armazenamento interno) usada na troca.
const phoneSyncFolder = 'Android/data/$syncPackage/files/sync';

/// Onde o app do celular guarda as músicas baixadas por ele (aparecem como `Music/Downloads/`).
const phoneDownloadsFolder = 'Android/data/$syncPackage/files/Downloads';

const phoneStateFile = 'phone_state.json';
const incomingFile = 'incoming.json';
const resultFile = 'result.json';

/// O que a sincronização do computador usa da biblioteca do app (o `AppController`).
abstract interface class SyncLibrary {
  List<Track> get tracks;
  List<Playlist> get playlists;
  Future<void> replacePlaylists(List<Playlist> list);
  Future<void> scan();
  void notice(String message);
}

List<Map<String, Object?>> _playlistsJson(List<Playlist> list) => [
  for (final p in list) p.toJson(),
];

List<Playlist> _playlistsFrom(Object? raw) => [
  for (final j in (raw as List? ?? const []))
    Playlist.fromJson((j as Map).cast<String, dynamic>()),
];

/// Estado publicado pelo celular.
class PhoneState {
  const PhoneState({required this.revision, required this.playlists});

  /// Aumenta a cada mudança de playlists no celular.
  final int revision;
  final List<Playlist> playlists;

  Map<String, Object?> toJson() => {
    'format': syncFormat,
    'revision': revision,
    'playlists': _playlistsJson(playlists),
  };

  factory PhoneState.fromJson(Map<String, dynamic> j) => PhoneState(
    revision: (j['revision'] as num?)?.toInt() ?? 0,
    playlists: _playlistsFrom(j['playlists']),
  );
}

/// Pedido do computador para o celular.
class SyncIncoming {
  const SyncIncoming({
    required this.syncId,
    required this.baseRevision,
    required this.playlists,
    this.scan = const [],
    this.added = 0,
  });

  final String syncId;

  /// Revisão do celular sobre a qual [playlists] foi calculado. Se o celular mudou
  /// desde então, ele só acrescenta (nada é apagado).
  final int baseRevision;

  /// Playlists completas do celular depois da sincronização (chaves do celular).
  final List<Playlist> playlists;

  /// Arquivos enviados (relativos ao armazenamento interno, ex. `Music/Rock/a.mp3`)
  /// para o app pedir ao sistema que os indexe já.
  final List<String> scan;

  /// Quantas músicas novas chegaram.
  final int added;

  Map<String, Object?> toJson() => {
    'format': syncFormat,
    'syncId': syncId,
    'baseRevision': baseRevision,
    'playlists': _playlistsJson(playlists),
    'scan': scan,
    'added': added,
  };

  factory SyncIncoming.fromJson(Map<String, dynamic> j) {
    if ((j['format'] as num?)?.toInt() != syncFormat) {
      throw const FormatException('Formato de sincronização desconhecido');
    }
    return SyncIncoming(
      syncId: j['syncId'] as String,
      baseRevision: (j['baseRevision'] as num).toInt(),
      playlists: _playlistsFrom(j['playlists']),
      scan: [for (final s in (j['scan'] as List? ?? const [])) s as String],
      added: (j['added'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Resposta do celular.
class SyncResult {
  const SyncResult({
    required this.syncId,
    required this.status,
    this.revision = 0,
  });

  final String syncId;

  /// `applied` (tudo aplicado), `merged` (o celular tinha mudado: só acrescentou)
  /// ou `error`.
  final String status;
  final int revision;

  static const applied = 'applied';
  static const merged = 'merged';
  static const error = 'error';

  Map<String, Object?> toJson() => {
    'syncId': syncId,
    'status': status,
    'revision': revision,
  };

  factory SyncResult.fromJson(Map<String, dynamic> j) => SyncResult(
    syncId: j['syncId'] as String? ?? '',
    status: j['status'] as String? ?? error,
    revision: (j['revision'] as num?)?.toInt() ?? 0,
  );
}

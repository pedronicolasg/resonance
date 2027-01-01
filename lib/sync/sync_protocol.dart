/// Formato dos arquivos trocados entre o computador e o celular na sincronização
/// por USB (depuração USB / adb).
///
/// O computador nunca mexe no armazenamento privado do app: ele só lê e escreve
/// arquivos na pasta própria do app no armazenamento compartilhado
/// (`Android/data/<pacote>/files/sync`), que o adb alcança e o app lê sem permissão.
///
/// 1. O app publica `phone_state.json` (revisão dos dados + assinatura da biblioteca).
/// 2. O computador deixa um pedido em `incoming.json`:
///    - `apply`: troca TODOS os dados do app (playlists, favoritas, contadores,
///      edições, letras, bubbles salvas) pelos que vêm no pedido; as capas personalizadas vão
///      antes, na subpasta `covers/`;
///    - `export`: o app grava os próprios dados em `export.json` (e as capas
///      personalizadas em `covers/`) para o computador trazer.
/// 3. O app executa, grava `result.json` e publica o novo estado.
library;

import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../data/models.dart';
import '../data/track.dart';
import '../data/user_data.dart';

const syncFormat = 4;
const syncPackage = 'br.resonance.resonance';
const syncAction = 'br.resonance.action.SYNC';

/// Pasta compartilhada (relativa à raiz do armazenamento interno) usada na troca.
const phoneSyncFolder = 'Android/data/$syncPackage/files/sync';

/// Onde o app do celular guarda as músicas baixadas por ele (aparecem como `Music/Downloads/`).
const phoneDownloadsFolder = 'Android/data/$syncPackage/files/Downloads';

const phoneStateFile = 'phone_state.json';
const incomingFile = 'incoming.json';
const resultFile = 'result.json';
const exportFile = 'export.json';
const coversFolder = 'covers';

/// O que a sincronização do computador usa do app (o `AppController`).
abstract interface class SyncLibrary {
  List<Track> get tracks;

  /// Aumenta a cada mudança nos dados do usuário (playlists, favoritas…).
  int get dataRevision;

  /// Fotografia dos dados do usuário.
  UserData get userData;

  /// Pasta das capas personalizadas deste aparelho (null = sem suporte).
  String? get coversDir;

  /// Troca todos os dados do usuário por [data] (o resultado de uma sincronização).
  Future<void> importUserData(UserData data);
  Future<void> scan();
  void notice(String message);
}

// ------------------------------------------------------------------ dados

/// Dados do usuário como JSON. Capas personalizadas viajam só pelo nome do
/// arquivo (cada aparelho as guarda na própria pasta).
Map<String, Object?> userDataToJson(UserData d) {
  final stats = SplayTreeMap<String, PlayStat>.of(d.stats);
  final edits = SplayTreeMap<String, TrackEdit>.of(d.edits);
  final lyrics = SplayTreeMap<String, String>.of(d.lyrics);
  final bubbles = SplayTreeMap<String, List<SavedBubble>>.of(d.bubbles);
  return {
    'playlists': [for (final pl in d.playlists) pl.toJson()],
    'favorites': d.favorites.toList()..sort(),
    'stats': {for (final e in stats.entries) e.key: e.value.toJson()},
    'edits': {
      for (final e in edits.entries)
        if (!e.value.isEmpty)
          e.key: {
            ...e.value.toJson()..remove('coverPath'),
            if (e.value.coverPath != null)
              'coverFile': p.basename(e.value.coverPath!),
          },
    },
    'lyrics': {for (final e in lyrics.entries) e.key: e.value},
    // Fora quando vazio: a impressão digital dos dados não muda sem bubbles.
    if (bubbles.isNotEmpty)
      'bubbles': {
        for (final e in bubbles.entries)
          e.key: [for (final b in e.value) b.toJson()],
      },
  };
}

/// Inverso de [userDataToJson]; [coverPath] diz onde cada capa fica neste aparelho.
UserData userDataFromJson(
  Map<String, dynamic> j, {
  String? Function(String file)? coverPath,
}) {
  Map<String, dynamic> obj(Object? v) =>
      ((v as Map?) ?? const {}).cast<String, dynamic>();
  return UserData(
    playlists: [
      for (final x in (j['playlists'] as List? ?? const []))
        Playlist.fromJson((x as Map).cast<String, dynamic>()),
    ],
    favorites: {
      for (final k in (j['favorites'] as List? ?? const [])) k as String,
    },
    stats: {
      for (final e in obj(j['stats']).entries)
        e.key: PlayStat.fromJson((e.value as Map).cast<String, dynamic>()),
    },
    edits: {
      for (final e in obj(j['edits']).entries)
        e.key: () {
          final m = (e.value as Map).cast<String, dynamic>();
          final file = m['coverFile'] as String?;
          final base = TrackEdit.fromJson(m);
          return TrackEdit(
            title: base.title,
            artist: base.artist,
            album: base.album,
            year: base.year,
            trackNumber: base.trackNumber,
            coverPath: file == null ? null : coverPath?.call(file),
          );
        }(),
    },
    lyrics: {
      for (final e in obj(j['lyrics']).entries) e.key: e.value as String,
    },
    bubbles: {
      for (final e in obj(j['bubbles']).entries)
        e.key: [
          for (final b in e.value as List)
            SavedBubble.fromJson((b as Map).cast<String, dynamic>()),
        ],
    },
  );
}

/// Impressão digital dos dados (para saber se mudaram desde a última sincronização).
String userDataHash(UserData d) =>
    md5.convert(utf8.encode(jsonEncode(userDataToJson(d)))).toString();

/// Assinatura leve da biblioteca (caminhos e tamanhos).
String libraryHash(Iterable<Track> tracks) {
  final parts = [for (final t in tracks) '${t.key}|${t.size}']..sort();
  return md5.convert(utf8.encode(parts.join('\n'))).toString();
}

// ---------------------------------------------------------------- mensagens

/// Estado publicado pelo celular.
class PhoneState {
  const PhoneState({required this.revision, this.library = ''});

  /// Aumenta a cada mudança nos dados do usuário no celular.
  final int revision;

  /// Assinatura das músicas que o celular lista (muda quando chegam ou saem músicas).
  final String library;

  Map<String, Object?> toJson() => {
    'format': syncFormat,
    'revision': revision,
    'library': library,
  };

  /// Null se o app do celular for de uma versão que não entende este protocolo.
  static PhoneState? fromJson(Map<String, dynamic> j) {
    if ((j['format'] as num?)?.toInt() != syncFormat) return null;
    return PhoneState(
      revision: (j['revision'] as num?)?.toInt() ?? 0,
      library: j['library'] as String? ?? '',
    );
  }
}

enum SyncKind { apply, export }

/// Pedido do computador para o celular.
class SyncIncoming {
  const SyncIncoming({
    required this.syncId,
    required this.kind,
    this.data,
    this.scan = const [],
    this.removed = const [],
    this.added = 0,
  });

  final String syncId;
  final SyncKind kind;

  /// `apply`: os dados que passam a valer no celular.
  final UserData? data;

  /// Arquivos que chegaram (relativos ao armazenamento interno, ex. `Music/Rock/a.mp3`)
  /// e que o app pede ao sistema para indexar já.
  final List<String> scan;

  /// Arquivos que saíram ou mudaram de lugar, para o sistema esquecê-los.
  final List<String> removed;

  /// Quantas músicas novas chegaram.
  final int added;

  Map<String, Object?> toJson() => {
    'format': syncFormat,
    'syncId': syncId,
    'kind': kind.name,
    if (data != null) 'data': userDataToJson(data!),
    'scan': scan,
    'removed': removed,
    'added': added,
  };

  factory SyncIncoming.fromJson(
    Map<String, dynamic> j, {
    String? Function(String file)? coverPath,
  }) {
    if ((j['format'] as num?)?.toInt() != syncFormat) {
      throw const FormatException('Formato de sincronização desconhecido');
    }
    final data = j['data'];
    return SyncIncoming(
      syncId: j['syncId'] as String,
      kind: SyncKind.values.byName(j['kind'] as String),
      data: data == null
          ? null
          : userDataFromJson(
              (data as Map).cast<String, dynamic>(),
              coverPath: coverPath,
            ),
      scan: [for (final s in (j['scan'] as List? ?? const [])) s as String],
      removed: [
        for (final s in (j['removed'] as List? ?? const [])) s as String,
      ],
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
    this.message,
  });

  final String syncId;

  /// `applied` ou `error`.
  final String status;
  final int revision;
  final String? message;

  static const applied = 'applied';
  static const error = 'error';

  Map<String, Object?> toJson() => {
    'syncId': syncId,
    'status': status,
    'revision': revision,
    if (message != null) 'message': message,
  };

  factory SyncResult.fromJson(Map<String, dynamic> j) => SyncResult(
    syncId: j['syncId'] as String? ?? '',
    status: j['status'] as String? ?? error,
    revision: (j['revision'] as num?)?.toInt() ?? 0,
    message: j['message'] as String?,
  );
}

/// Lógica pura da sincronização com o celular: quem é quem entre as músicas dos dois
/// lados (sem duplicar) e a junção das playlists. Nada aqui faz E/S.
library;

import '../core/formatters.dart';
import '../data/models.dart';

/// Um arquivo de música de um dos lados.
class SyncFile {
  const SyncFile({required this.key, required this.size, required this.path});

  /// `Track.key` que o arquivo tem (ou terá) no app daquele lado (`Music/Rock/a.mp3`).
  final String key;
  final int size;

  /// Caminho real: absoluto no computador, no aparelho (`/sdcard/...`) no celular.
  final String path;

  String get name {
    final i = key.lastIndexOf('/');
    return (i < 0 ? key : key.substring(i + 1)).toLowerCase();
  }

  @override
  String toString() => key;
}

/// Uma cópia a fazer: [file] vai para [targetKey] do outro lado.
class SyncCopy {
  const SyncCopy(this.file, this.targetKey);
  final SyncFile file;
  final String targetKey;
}

class LibraryMatch {
  LibraryMatch({
    required this.pcToPhone,
    required this.phoneToPc,
    required this.toPush,
    required this.toPull,
  });

  /// Chave no computador → chave no celular (inclui as que serão enviadas).
  final Map<String, String> pcToPhone;

  /// Chave no celular → chave no computador (inclui as que serão trazidas).
  final Map<String, String> phoneToPc;

  /// Músicas que só existem no computador.
  final List<SyncCopy> toPush;

  /// Músicas que só existem no celular (só quando trazer está ligado).
  final List<SyncCopy> toPull;
}

typedef FileHash = Future<String?> Function(SyncFile file);

/// Descobre quais músicas já existem do outro lado, mesmo com outro nome ou pasta.
///
/// Mesma música = mesmo caminho (sem diferenciar maiúsculas, como nos dois sistemas
/// de arquivos), ou mesmo nome de arquivo e tamanho, ou mesmo tamanho e mesmo
/// conteúdo (hash calculado só nesses casos). Nada que já existe é enviado de novo.
Future<LibraryMatch> matchLibraries({
  required List<SyncFile> pc,
  required List<SyncFile> phone,
  required FileHash pcHash,
  required FileHash phoneHash,
  bool pull = false,
}) async {
  final pcToPhone = <String, String>{};
  final phoneToPc = <String, String>{};
  final toPush = <SyncCopy>[];
  final toPull = <SyncCopy>[];

  final hashes = <SyncFile, String?>{};
  Future<bool> sameContent(
    SyncFile a,
    FileHash ha,
    SyncFile b,
    FileHash hb,
  ) async {
    if (a.size != b.size || a.size <= 0) return false;
    final x = hashes.containsKey(a) ? hashes[a] : (hashes[a] = await ha(a));
    final y = hashes.containsKey(b) ? hashes[b] : (hashes[b] = await hb(b));
    return x != null && x == y;
  }

  Map<String, List<SyncFile>> index(
    List<SyncFile> list,
    String Function(SyncFile) by,
  ) {
    final m = <String, List<SyncFile>>{};
    for (final f in list) {
      (m[by(f)] ??= []).add(f);
    }
    return m;
  }

  final phoneByKey = {for (final f in phone) f.key.toLowerCase(): f};
  final phoneByName = index(phone, (f) => '${f.name}|${f.size}');
  final phoneBySize = index(phone, (f) => '${f.size}');
  final pcByKey = {for (final f in pc) f.key.toLowerCase(): f};
  final pcByName = index(pc, (f) => '${f.name}|${f.size}');
  final pcBySize = index(pc, (f) => '${f.size}');

  Future<SyncFile?> find(
    SyncFile f,
    FileHash own,
    Map<String, SyncFile> byKey,
    Map<String, List<SyncFile>> byName,
    Map<String, List<SyncFile>> bySize,
    FileHash other,
  ) async {
    final exact = byKey[f.key.toLowerCase()];
    if (exact != null) return exact;
    final named = byName['${f.name}|${f.size}'];
    if (named != null && named.isNotEmpty) return named.first;
    for (final c in bySize['${f.size}'] ?? const <SyncFile>[]) {
      if (await sameContent(f, own, c, other)) return c;
    }
    return null;
  }

  for (final f in pc) {
    final m = await find(
      f,
      pcHash,
      phoneByKey,
      phoneByName,
      phoneBySize,
      phoneHash,
    );
    if (m != null) {
      pcToPhone[f.key] = m.key;
      phoneToPc.putIfAbsent(m.key, () => f.key);
    } else {
      // O caminho é o mesmo do computador; nada no celular ocupa essa chave
      // (senão teria casado acima).
      pcToPhone[f.key] = f.key;
      phoneToPc.putIfAbsent(f.key, () => f.key);
      toPush.add(SyncCopy(f, f.key));
    }
  }

  for (final f in phone) {
    if (phoneToPc.containsKey(f.key)) continue;
    // Cópia extra no celular de uma música que o computador já tem: não traz de novo.
    final m = await find(f, phoneHash, pcByKey, pcByName, pcBySize, pcHash);
    if (m != null) {
      phoneToPc[f.key] = m.key;
    } else if (pull) {
      phoneToPc[f.key] = f.key;
      pcToPhone.putIfAbsent(f.key, () => f.key);
      toPull.add(SyncCopy(f, f.key));
    }
  }

  return LibraryMatch(
    pcToPhone: pcToPhone,
    phoneToPc: phoneToPc,
    toPush: toPush,
    toPull: toPull,
  );
}

// ------------------------------------------------------------------ playlists

/// Como uma playlist estava num lado ao fim da última sincronização.
class PlaylistSnap {
  const PlaylistSnap(this.name, this.keys);
  final String name;

  /// Chaves no espaço comum (chaves do celular).
  final List<String> keys;

  Map<String, Object?> toJson() => {'name': name, 'keys': keys};

  factory PlaylistSnap.fromJson(Map<String, dynamic> j) => PlaylistSnap(
    j['name'] as String? ?? '',
    [for (final k in (j['keys'] as List? ?? const [])) k as String],
  );
}

/// O que cada lado tinha ao fim da última sincronização com um aparelho.
/// Serve para saber o que foi removido ou apagado desde então.
class SyncBase {
  const SyncBase({this.pc = const {}, this.phone = const {}});

  final Map<String, PlaylistSnap> pc;
  final Map<String, PlaylistSnap> phone;

  Map<String, Object?> toJson() => {
    'pc': {for (final e in pc.entries) e.key: e.value.toJson()},
    'phone': {for (final e in phone.entries) e.key: e.value.toJson()},
  };

  factory SyncBase.fromJson(Map<String, dynamic> j) {
    Map<String, PlaylistSnap> side(Object? raw) => {
      for (final e in ((raw as Map?) ?? const {}).entries)
        e.key as String: PlaylistSnap.fromJson(
          (e.value as Map).cast<String, dynamic>(),
        ),
    };
    return SyncBase(pc: side(j['pc']), phone: side(j['phone']));
  }
}

class PlaylistMerge {
  const PlaylistMerge({
    required this.pc,
    required this.phone,
    required this.base,
    required this.pcChanged,
    required this.phoneChanged,
  });

  /// Playlists finais do computador (chaves do computador).
  final List<Playlist> pc;

  /// Playlists finais do celular (chaves do celular).
  final List<Playlist> phone;

  /// Base a guardar se o celular confirmar.
  final SyncBase base;

  /// Quantas playlists mudaram (criadas, alteradas ou apagadas) em cada lado.
  final int pcChanged;
  final int phoneChanged;
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Junta duas listas de faixas a partir do que cada lado tinha na última vez:
/// o que um lado acrescentou entra, o que um lado tirou sai (a não ser que o
/// outro lado tenha acabado de acrescentar). A ordem vem do lado que mudou a
/// ordem (o computador, se os dois mudaram).
List<String> mergeKeys({
  required List<String> pc,
  required List<String> phone,
  List<String>? basePc,
  List<String>? basePhone,
}) {
  final bPc = (basePc ?? const <String>[]).toSet();
  final bPh = (basePhone ?? const <String>[]).toSet();
  final cPc = pc.toSet();
  final cPh = phone.toSet();
  final addedPc = cPc.difference(bPc);
  final addedPh = cPh.difference(bPh);
  final removed = {
    ...bPc.difference(cPc).difference(addedPh),
    ...bPh.difference(cPh).difference(addedPc),
  };

  final pcMoved = basePc == null || !_sameList(pc, basePc);
  final phoneMoved = basePhone == null || !_sameList(phone, basePhone);
  final phoneFirst = phoneMoved && !pcMoved;
  final primary = phoneFirst ? phone : pc;
  final secondary = phoneFirst ? pc : phone;

  final out = <String>[];
  final seen = <String>{};
  for (final k in primary) {
    if (!removed.contains(k) && seen.add(k)) out.add(k);
  }
  for (var i = 0; i < secondary.length; i++) {
    final k = secondary[i];
    if (removed.contains(k) || seen.contains(k)) continue;
    // Entra logo depois da faixa que vinha antes dela no outro lado (ou no fim).
    var at = out.length;
    for (var j = i - 1; j >= 0; j--) {
      final prev = out.indexOf(secondary[j]);
      if (prev >= 0) {
        at = prev + 1;
        break;
      }
    }
    out.insert(at, k);
    seen.add(k);
  }
  return out;
}

/// Junta as playlists do computador e do celular.
///
/// Playlists são casadas pelo id (que passa a ser o mesmo nos dois lados) ou, se
/// nunca foram sincronizadas, pelo nome. Criadas de um lado aparecem do outro;
/// apagadas de um lado somem do outro, a não ser que o outro lado as tenha mudado.
///
/// [toCanonical] leva uma chave do computador para o espaço comum (chaves do
/// celular) e [toPc] faz o caminho inverso (null = o computador não tem a música).
/// [phoneHas] diz se a música (chave do celular) existe ou vai existir no celular;
/// as que não existem de um lado não entram nas playlists dele (a não ser que já
/// estivessem lá).
PlaylistMerge mergePlaylists({
  required List<Playlist> pc,
  required List<Playlist> phone,
  required SyncBase base,
  required String Function(String pcKey) toCanonical,
  required String? Function(String phoneKey) toPc,
  required bool Function(String phoneKey) phoneHas,
}) {
  PlaylistSnap snap(Playlist p, {required bool fromPc}) => PlaylistSnap(
    p.name,
    [for (final k in p.keys) fromPc ? toCanonical(k) : k],
  );

  final phoneById = {for (final p in phone) p.id: p};

  // Pares (playlist do computador, playlist do celular).
  final pairs = <(Playlist?, Playlist?)>[];
  final pairedPhone = <String>{};
  for (final p in pc) {
    final q = phoneById[p.id];
    if (q != null) pairedPhone.add(q.id);
    pairs.add((p, q));
  }
  for (final q in phone) {
    if (!pairedPhone.contains(q.id)) pairs.add((null, q));
  }
  // Nunca sincronizadas dos dois lados e com o mesmo nome: são a mesma playlist.
  for (var i = 0; i < pairs.length; i++) {
    final (p, q) = pairs[i];
    if (p == null || q != null || base.phone.containsKey(p.id)) continue;
    final name = foldText(p.name.trim());
    final j = pairs.indexWhere(
      (e) =>
          e.$1 == null &&
          e.$2 != null &&
          !base.pc.containsKey(e.$2!.id) &&
          foldText(e.$2!.name.trim()) == name,
    );
    if (j < 0) continue;
    pairs[i] = (p, pairs[j].$2);
    pairs.removeAt(j);
    if (j < i) i--;
  }

  final outPc = <Playlist>[];
  final outPhone = <Playlist>[];
  final nextPc = <String, PlaylistSnap>{};
  final nextPhone = <String, PlaylistSnap>{};
  var pcChanged = 0;
  var phoneChanged = 0;

  bool changedSince(PlaylistSnap now, PlaylistSnap? then) =>
      then == null || now.name != then.name || !_sameList(now.keys, then.keys);

  void emit({
    required String id,
    required int createdMs,
    required String name,
    required List<String> keys,
    PlaylistSnap? curPc,
    PlaylistSnap? curPhone,
    Playlist? originalPc,
    Playlist? originalPhone,
  }) {
    // Computador: só músicas que ele tem (ou que já estavam na lista dele).
    final pcKeys = <String>[];
    final pcCanon = <String>[];
    final hadPc = (curPc?.keys ?? const []).toSet();
    for (final k in keys) {
      final local = toPc(k);
      if (local != null) {
        pcKeys.add(local);
        pcCanon.add(k);
      } else if (hadPc.contains(k)) {
        pcKeys.add(k);
        pcCanon.add(k);
      }
    }
    final hadPhone = (curPhone?.keys ?? const []).toSet();
    final phoneKeys = [
      for (final k in keys)
        if (phoneHas(k) || hadPhone.contains(k)) k,
    ];
    final p = Playlist(id: id, name: name, keys: pcKeys, createdMs: createdMs);
    final q = Playlist(
      id: id,
      name: name,
      keys: phoneKeys,
      createdMs: createdMs,
    );
    outPc.add(p);
    outPhone.add(q);
    nextPc[id] = PlaylistSnap(name, pcCanon);
    nextPhone[id] = PlaylistSnap(name, phoneKeys);
    if (originalPc == null ||
        originalPc.id != id ||
        originalPc.name != name ||
        !_sameList(originalPc.keys, pcKeys)) {
      pcChanged++;
    }
    if (originalPhone == null ||
        originalPhone.id != id ||
        originalPhone.name != name ||
        !_sameList(originalPhone.keys, phoneKeys)) {
      phoneChanged++;
    }
  }

  for (final (p, q) in pairs) {
    final cPc = p == null ? null : snap(p, fromPc: true);
    final cPh = q == null ? null : snap(q, fromPc: false);
    final bPc = p == null ? null : base.pc[p.id];
    final bPh = q == null ? null : base.phone[q.id];

    if (p != null && q != null) {
      final pcRenamed = bPc == null || cPc!.name != bPc.name;
      final phoneRenamed = bPh != null && cPh!.name != bPh.name;
      emit(
        id: p.id,
        createdMs: p.createdMs,
        name: phoneRenamed && !(pcRenamed && bPc != null) ? q.name : p.name,
        keys: mergeKeys(
          pc: cPc!.keys,
          phone: cPh!.keys,
          basePc: bPc?.keys,
          basePhone: bPh?.keys,
        ),
        curPc: cPc,
        curPhone: cPh,
        originalPc: p,
        originalPhone: q,
      );
    } else if (p != null) {
      final wasOnPhone = base.phone[p.id];
      if (wasOnPhone != null && !changedSince(cPc!, base.pc[p.id])) {
        pcChanged++; // apagada no celular: apaga aqui também
        continue;
      }
      emit(
        id: p.id,
        createdMs: p.createdMs,
        name: p.name,
        keys: cPc!.keys,
        curPc: cPc,
        originalPc: p,
      );
    } else if (q != null) {
      final wasOnPc = base.pc[q.id];
      if (wasOnPc != null && !changedSince(cPh!, base.phone[q.id])) {
        phoneChanged++; // apagada no computador: apaga no celular também
        continue;
      }
      emit(
        id: q.id,
        createdMs: q.createdMs,
        name: q.name,
        keys: cPh!.keys,
        curPhone: cPh,
        originalPhone: q,
      );
    }
  }

  return PlaylistMerge(
    pc: outPc,
    phone: outPhone,
    base: SyncBase(pc: nextPc, phone: nextPhone),
    pcChanged: pcChanged,
    phoneChanged: phoneChanged,
  );
}

/// Junta [incoming] às playlists do celular sem apagar nada: usada quando o
/// celular mudou depois que o computador leu o estado dele.
List<Playlist> addOnlyMerge(List<Playlist> current, List<Playlist> incoming) {
  final out = [...current];
  for (final inc in incoming) {
    var i = out.indexWhere((p) => p.id == inc.id);
    if (i < 0) {
      final name = foldText(inc.name.trim());
      i = out.indexWhere((p) => foldText(p.name.trim()) == name);
    }
    if (i < 0) {
      out.add(inc);
      continue;
    }
    final cur = out[i];
    final keys = [...cur.keys];
    for (final k in inc.keys) {
      if (!keys.contains(k)) keys.add(k);
    }
    out[i] = cur.copyWith(keys: keys);
  }
  return out;
}

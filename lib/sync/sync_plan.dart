/// Lógica pura do espelhamento entre computador e celular: o que copiar, mover e
/// apagar para que o destino fique igual à origem, copiando só o que for diferente.
/// Nada aqui faz E/S.
library;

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

/// Um arquivo do destino que precisa mudar de lugar para ficar com a chave da origem.
class MirrorMove {
  const MirrorMove(this.file, this.targetKey);
  final SyncFile file;
  final String targetKey;
}

/// O que fazer para o destino ficar idêntico à origem.
class MirrorPlan {
  const MirrorPlan({
    this.copy = const [],
    this.moves = const [],
    this.remove = const [],
    this.same = 0,
  });

  /// Arquivos da origem que faltam no destino (ou estão diferentes lá): vão ser copiados.
  final List<SyncFile> copy;

  /// Arquivos do destino que são iguais aos da origem mas estão em outro lugar.
  final List<MirrorMove> moves;

  /// Arquivos do destino que a origem não tem: vão ser apagados.
  final List<SyncFile> remove;

  /// Arquivos que já estavam certos (não mudam).
  final int same;

  int get copyBytes => copy.fold(0, (a, f) => a + f.size);
  bool get isEmpty => copy.isEmpty && moves.isEmpty && remove.isEmpty;
}

typedef FileHash = Future<String?> Function(SyncFile file);

/// Compara [source] e [dest] e diz o que falta para o destino ficar igual à origem.
///
/// Cada arquivo do destino casa com no máximo um da origem, na ordem: mesmo
/// caminho (sem diferenciar maiúsculas, como nos dois sistemas de arquivos) →
/// mesmo nome e tamanho → mesmo tamanho e mesmo conteúdo (hash, calculado só
/// nesses casos). O que casa fora do lugar é movido, não copiado de novo.
/// Mesmo caminho com tamanho diferente é arquivo diferente: é substituído.
Future<MirrorPlan> planMirror({
  required List<SyncFile> source,
  required List<SyncFile> dest,
  required FileHash sourceHash,
  required FileHash destHash,
}) async {
  final claimed = <SyncFile>{};
  final matchOf = <SyncFile, SyncFile>{};
  final stale = <SyncFile>{};

  // 1. Mesmo caminho.
  final destByKey = <String, SyncFile>{};
  for (final d in dest) {
    destByKey.putIfAbsent(d.key.toLowerCase(), () => d);
  }
  for (final s in source) {
    final d = destByKey[s.key.toLowerCase()];
    if (d == null || !claimed.add(d)) continue;
    matchOf[s] = d;
    if (d.size != s.size) stale.add(s);
  }

  // 2. Mesmo nome e tamanho.
  final byName = <String, List<SyncFile>>{};
  final bySize = <int, List<SyncFile>>{};
  for (final d in dest) {
    if (claimed.contains(d)) continue;
    (byName['${d.name}|${d.size}'] ??= []).add(d);
    (bySize[d.size] ??= []).add(d);
  }
  for (final s in source) {
    if (matchOf.containsKey(s)) continue;
    for (final d in byName['${s.name}|${s.size}'] ?? const <SyncFile>[]) {
      if (claimed.add(d)) {
        matchOf[s] = d;
        break;
      }
    }
  }

  // 3. Mesmo tamanho e mesmo conteúdo.
  final hashes = <SyncFile, String?>{};
  Future<String?> hashOf(SyncFile f, FileHash fn) async =>
      hashes.containsKey(f) ? hashes[f] : (hashes[f] = await fn(f));
  for (final s in source) {
    if (matchOf.containsKey(s) || s.size <= 0) continue;
    for (final d in bySize[s.size] ?? const <SyncFile>[]) {
      if (claimed.contains(d)) continue;
      final a = await hashOf(s, sourceHash);
      if (a == null) break;
      final b = await hashOf(d, destHash);
      if (b != null && a == b) {
        claimed.add(d);
        matchOf[s] = d;
        break;
      }
    }
  }

  final copy = <SyncFile>[];
  final moves = <MirrorMove>[];
  var same = 0;
  for (final s in source) {
    final d = matchOf[s];
    if (d == null || stale.contains(s)) {
      copy.add(s);
    } else if (d.key.toLowerCase() != s.key.toLowerCase()) {
      moves.add(MirrorMove(d, s.key));
    } else {
      same++;
    }
  }
  return MirrorPlan(
    copy: copy,
    moves: moves,
    remove: [
      for (final d in dest)
        if (!claimed.contains(d)) d,
    ],
    same: same,
  );
}

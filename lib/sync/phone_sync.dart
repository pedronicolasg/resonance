/// Lado do computador da sincronização com o celular pela depuração USB.
///
/// É um espelhamento absoluto, num sentido escolhido: o destino fica EXATAMENTE
/// como a origem — músicas (o que já é igual não é copiado de novo), playlists,
/// favoritas, contadores de reprodução, edições de metadados, capas
/// personalizadas e letras. O que o destino tem e a origem não tem é apagado.
/// Com a sincronização automática ligada, roda sozinha quando o celular é
/// conectado e de novo quando algo muda com ele conectado.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/desktop_library_source.dart' show desktopAudioExtensions;
import 'adb.dart';
import 'sync_plan.dart';
import 'sync_protocol.dart';

/// Situação da conexão com o celular.
enum PhoneLink {
  unknown,
  noAdb,
  noDevice,
  unauthorized,
  offline,
  notInstalled,
  ready,
}

/// Quem manda: o destino passa a ser uma cópia exata dele.
enum SyncDirection { pcToPhone, phoneToPc }

/// O que uma sincronização vai fazer (calculado antes de mexer em qualquer arquivo).
class SyncPlan {
  const SyncPlan({
    required this.direction,
    required this.device,
    required this.mirror,
  });

  final SyncDirection direction;
  final String device;
  final MirrorPlan mirror;

  int get copies => mirror.copy.length;
  int get moves => mirror.moves.length;
  int get removals => mirror.remove.length;
  int get bytes => mirror.copyBytes;

  /// Apaga músicas do destino.
  bool get destructive => removals > 0;

  String get destination =>
      direction == SyncDirection.pcToPhone ? 'o celular' : 'o computador';
  String get origin =>
      direction == SyncDirection.pcToPhone ? 'computador' : 'celular';

  /// Nomes de algumas das músicas que serão apagadas.
  List<String> get removalSample => [
    for (final f in mirror.remove.take(5)) f.key.replaceFirst('Music/', ''),
  ];
}

class PhoneSyncReport {
  const PhoneSyncReport({
    required this.device,
    required this.at,
    required this.direction,
    this.copied = 0,
    this.moved = 0,
    this.removed = 0,
    this.same = 0,
    this.failed = 0,
    this.dataSynced = false,
    this.pending = false,
    this.dataSkipped = false,
    this.removalsSkipped = false,
  });

  final String device;
  final DateTime at;
  final SyncDirection direction;

  /// Músicas copiadas, movidas de lugar e apagadas no destino.
  final int copied;
  final int moved;
  final int removed;

  /// Músicas que já estavam iguais (não mudaram).
  final int same;
  final int failed;

  /// Playlists, favoritas, contadores, edições, capas e letras foram trocados.
  final bool dataSynced;

  /// O app do celular ainda não aplicou o pedido (vai aplicar ao abrir).
  final bool pending;

  /// O app do celular nunca foi aberto com esta versão: os dados ficaram de fora.
  final bool dataSkipped;

  /// Houve falha em algum envio: nada foi apagado do destino, por segurança.
  final bool removalsSkipped;

  bool get changedSomething =>
      copied > 0 || moved > 0 || removed > 0 || dataSynced;

  String get summary {
    String n(int v, String one, String many) => v == 1 ? '1 $one' : '$v $many';
    final to = direction == SyncDirection.pcToPhone ? 'celular' : 'computador';
    final parts = [
      if (copied > 0) n(copied, 'música copiada', 'músicas copiadas'),
      if (moved > 0) n(moved, 'música reorganizada', 'músicas reorganizadas'),
      if (removed > 0) n(removed, 'música apagada', 'músicas apagadas'),
      if (dataSynced)
        'playlists, favoritas, estatísticas, letras e capas atualizadas',
    ];
    var text = parts.isEmpty
        ? 'Tudo em dia com $device.'
        : 'Agora o $to está igual: ${parts.join(', ')}.';
    if (failed > 0) {
      text += ' ${n(failed, 'música falhou', 'músicas falharam')}.';
    }
    if (removalsSkipped) {
      text += ' Nada foi apagado por causa das falhas; sincronize de novo.';
    }
    if (pending) {
      text += ' O restante entra no celular quando você abrir o Resonance.';
    }
    if (dataSkipped) {
      text += ' Abra o Resonance no celular uma vez e sincronize de novo para levar playlists, letras e o restante.';
    }
    return text;
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Obtém o adb; com [download], baixa se faltar. Lança se não houver.
typedef AdbProvider = Future<Adb> Function({
  required bool download,
  required void Function(String note) onNote,
});

/// Pede a confirmação do usuário antes de apagar músicas do destino.
typedef SyncConfirm = Future<bool> Function(SyncPlan plan);

class PhoneSync extends ChangeNotifier {
  PhoneSync({
    required this.app,
    required this.musicDir,
    required this.stateDir,
    required this.adbProvider,
    this.pollInterval = const Duration(seconds: 4),
    this.stateTimeout = const Duration(seconds: 25),
    this.resultTimeout = const Duration(seconds: 40),
    this.waitStep = const Duration(seconds: 1),
    this.autoMinInterval = const Duration(seconds: 20),
  });

  final SyncLibrary app;

  /// Pasta Music do computador (destino das músicas trazidas do celular).
  final Directory musicDir;

  /// Pasta privada da sincronização (ajustes e base de cada aparelho).
  final Directory stateDir;
  final AdbProvider adbProvider;
  final Duration pollInterval;
  final Duration stateTimeout;
  final Duration resultTimeout;
  final Duration waitStep;

  /// Intervalo mínimo entre duas sincronizações automáticas.
  final Duration autoMinInterval;

  /// Sincronizar sozinho ao conectar o celular (e quando algo muda com ele conectado).
  bool autoSync = false;

  /// Quem manda. O destino é apagado/reescrito para ficar igual a ele.
  SyncDirection direction = SyncDirection.pcToPhone;

  PhoneLink link = PhoneLink.unknown;
  AdbDevice? device;
  bool syncing = false;

  /// Andamento em texto e de 0 a 1 (null = indeterminado).
  String? note;
  double? progress;
  String? error;
  PhoneSyncReport? lastReport;

  Adb? _adb;
  Timer? _timer;
  bool _ticking = false;
  bool _cancel = false;
  bool _disposed = false;
  final Set<String> _handled = {};
  final Set<String> _missingApp = {};
  String? _lastSig;
  String? _pendingSig;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);

  File get _settingsFile => File(p.join(stateDir.path, 'settings.json'));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ------------------------------------------------------------------ ajustes

  Future<void> start() async {
    try {
      final raw = jsonDecode(await _settingsFile.readAsString()) as Map;
      autoSync = raw['auto'] == true;
      direction = raw['direction'] == 'phoneToPc'
          ? SyncDirection.phoneToPc
          : SyncDirection.pcToPhone;
    } catch (_) {
      // primeira vez
    }
    _notify();
    if (autoSync) _startPolling();
  }

  Future<void> _saveSettings() async {
    try {
      await stateDir.create(recursive: true);
      await _settingsFile.writeAsString(
        jsonEncode({'auto': autoSync, 'direction': direction.name}),
      );
    } catch (_) {}
  }

  Future<void> setAutoSync(bool v) async {
    autoSync = v;
    _notify();
    await _saveSettings();
    if (v) {
      if (await _getAdb(download: true) != null) _startPolling();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> setDirection(SyncDirection v) async {
    if (v == direction) return;
    direction = v;
    _lastSig = null;
    _pendingSig = null;
    _notify();
    await _saveSettings();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => unawaited(tick()));
    unawaited(tick());
  }

  void cancel() {
    if (syncing) _cancel = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  // ----------------------------------------------------------------- aparelho

  Future<Adb?> _getAdb({required bool download}) async {
    if (_adb != null) return _adb;
    try {
      _adb = await adbProvider(
        download: download,
        onNote: (n) {
          note = n;
          _notify();
        },
      );
      return _adb;
    } catch (e) {
      link = PhoneLink.noAdb;
      error = download ? 'Não foi possível obter o adb: $e' : null;
      return null;
    } finally {
      if (!syncing) note = null;
      _notify();
    }
  }

  /// Procura o celular. [download] baixa o adb se ele faltar.
  Future<AdbDevice?> refresh({bool download = false}) async {
    final adb = await _getAdb(download: download);
    if (adb == null) return null;
    final List<AdbDevice> list;
    try {
      list = await adb.devices();
    } on AdbException catch (e) {
      error = e.message;
      link = PhoneLink.noDevice;
      device = null;
      _notify();
      return null;
    }
    _handled.removeWhere((s) => !list.any((d) => d.serial == s && d.ready));
    final pick = list.where((d) => d.ready).firstOrNull ?? list.firstOrNull;
    device = pick;
    final next = switch (pick?.state) {
      null => PhoneLink.noDevice,
      'device' =>
        _missingApp.contains(pick!.serial)
            ? PhoneLink.notInstalled
            : PhoneLink.ready,
      'unauthorized' => PhoneLink.unauthorized,
      _ => PhoneLink.offline,
    };
    if (next != link) {
      link = next;
      if (link != PhoneLink.ready) _lastSig = null;
    }
    _notify();
    return pick;
  }

  /// Um passo da sincronização automática.
  Future<void> tick() async {
    if (_ticking || syncing || _disposed) return;
    _ticking = true;
    try {
      final d = await refresh();
      if (!autoSync || d == null || !d.ready) return;
      if (!_handled.contains(d.serial)) {
        _handled.add(d.serial);
        await _run(d, launchApp: true, automatic: true);
        return;
      }
      if (link != PhoneLink.ready) return;
      // Já sincronizado nesta conexão: sincroniza de novo se algo mudou e parou de mudar.
      final sig = await _signature(d.serial);
      if (sig == _lastSig) {
        _pendingSig = null;
      } else if (sig == _pendingSig) {
        _pendingSig = null;
        if (DateTime.now().difference(_lastRun) >= autoMinInterval) {
          await _run(d, launchApp: false, automatic: true);
        }
      } else {
        _pendingSig = sig;
      }
    } catch (_) {
      // a próxima volta tenta de novo
    } finally {
      _ticking = false;
    }
  }

  Object? _sigTracks;
  String _sigLibrary = '';

  Future<String> _signature(String serial) async {
    if (!identical(_sigTracks, app.tracks)) {
      _sigTracks = app.tracks;
      _sigLibrary = libraryHash(app.tracks);
    }
    final state = await _readPhoneState(serial);
    return '$_sigLibrary|${app.dataRevision}|${state?.revision}|${state?.library}|${direction.name}';
  }

  /// Sincroniza agora com o celular conectado. [confirm] é consultado antes de
  /// apagar músicas do destino; sem ele, apaga sem perguntar.
  Future<PhoneSyncReport?> syncNow({SyncConfirm? confirm}) async {
    if (syncing) return null;
    error = null;
    final d = await refresh(download: true);
    if (d == null || !d.ready) {
      error = switch (link) {
        PhoneLink.noAdb => error ?? 'adb indisponível.',
        PhoneLink.unauthorized =>
          'Aceite o pedido de depuração USB que apareceu no celular.',
        PhoneLink.offline =>
          'O celular não respondeu. Desconecte e conecte o cabo de novo.',
        _ =>
          'Nenhum celular encontrado. Conecte o cabo e ative a depuração USB.',
      };
      _notify();
      return null;
    }
    _handled.add(d.serial);
    return _run(d, launchApp: true, automatic: false, confirm: confirm);
  }

  // ------------------------------------------------------------ sincronização

  String get _syncDir => '/sdcard/$phoneSyncFolder';

  void _checkCancel() {
    if (_cancel) throw const _Cancelled();
  }

  void _progress(String text, [double? value]) {
    note = text;
    progress = value;
    _notify();
  }

  Future<PhoneSyncReport?> _run(
    AdbDevice d, {
    required bool launchApp,
    required bool automatic,
    SyncConfirm? confirm,
  }) async {
    final adb = _adb!;
    final s = d.serial;
    final dir = direction;
    final toPhone = dir == SyncDirection.pcToPhone;
    syncing = true;
    _cancel = false;
    error = null;
    _progress('Lendo o celular…');
    try {
      final pm = await adb.shell(s, 'pm path $syncPackage');
      if (!pm.contains('package:')) {
        _missingApp.add(s);
        link = PhoneLink.notInstalled;
        throw const AdbException(
          'O Resonance não está instalado neste celular.',
        );
      }
      _missingApp.remove(s);
      link = PhoneLink.ready;

      final rawState = await _readJson(s, phoneStateFile);
      var state = rawState == null ? null : PhoneState.fromJson(rawState);
      if (rawState != null && state == null) {
        throw const AdbException(
          'O Resonance do celular está desatualizado. Instale a versão nova e abra o app uma vez.',
        );
      }
      if (state == null && launchApp) {
        _progress('Abrindo o Resonance no celular…');
        await _launch(s);
        state = await _waitFor(() => _readPhoneState(s), stateTimeout);
      }
      _checkCancel();

      // Biblioteca do computador em dia (a automática não mexe na tela).
      if (!automatic) await app.scan();
      _checkCancel();

      _progress('Comparando as bibliotecas…');
      final phoneFiles = await _listPhone(s);
      final pcFiles = _pcFiles();
      final source = toPhone ? pcFiles : phoneFiles;
      final dest = toPhone ? phoneFiles : pcFiles;
      if (source.isEmpty && dest.isNotEmpty) {
        throw AdbException(
          toPhone
              ? 'A biblioteca do computador está vazia. Nada foi apagado do celular.'
              : 'O celular não tem músicas em Music. Nada foi apagado do computador.',
        );
      }
      final mirror = await planMirror(
        source: source,
        dest: dest,
        sourceHash: toPhone ? _md5Local : (f) => _md5Phone(s, f),
        destHash: toPhone ? (f) => _md5Phone(s, f) : _md5Local,
      );
      _checkCancel();

      final plan = SyncPlan(direction: dir, device: d.label, mirror: mirror);
      if (confirm != null && plan.destructive && !await confirm(plan)) {
        throw const _Cancelled();
      }
      _checkCancel();

      // ---- músicas ----
      final files = await _mirrorFiles(s, plan, state: state);
      _checkCancel();

      // ---- playlists, favoritas, estatísticas, edições, capas e letras ----
      var dataSynced = false;
      var pending = false;
      final scanned = files.scan.isNotEmpty || files.removed.isNotEmpty;
      if (state != null) {
        final base = await _loadBase(s);
        final hash = userDataHash(app.userData);
        final same =
            base != null &&
            base.hash == hash &&
            base.revision == state.revision;
        if (toPhone) {
          if (!same || scanned) {
            _progress('Enviando playlists, letras e capas…');
            final sent = await _pushData(
              s,
              sendData: !same,
              files: files,
              launchApp: launchApp,
            );
            if (sent == null) {
              pending = true;
            } else if (!same) {
              dataSynced = true;
              await _saveBase(s, _Base(hash, sent.revision));
            }
          }
        } else if (!same) {
          _progress('Trazendo playlists, letras e capas…');
          final result = await _pullData(s, launchApp: launchApp);
          if (result == null) {
            pending = true;
          } else {
            dataSynced = true;
            await _saveBase(
              s,
              _Base(userDataHash(app.userData), result.revision),
            );
          }
        }
      }

      if (!toPhone &&
          (files.copied > 0 || files.moved > 0 || files.removedCount > 0)) {
        await app.scan();
      }
      final report = PhoneSyncReport(
        device: d.label,
        at: DateTime.now(),
        direction: dir,
        copied: files.copied,
        moved: files.moved,
        removed: files.removedCount,
        same: mirror.same,
        failed: files.failed,
        dataSynced: dataSynced,
        pending: pending,
        dataSkipped: state == null,
        removalsSkipped: files.removalsSkipped,
      );
      lastReport = report;
      if (!automatic || report.changedSomething || report.dataSkipped) {
        app.notice(report.summary);
      }
      _lastSig = await _signature(s);
      return report;
    } on _Cancelled {
      error = 'Sincronização cancelada.';
      return null;
    } on AdbException catch (e) {
      error = e.message;
      return null;
    } catch (e) {
      error = 'Falha na sincronização: $e';
      return null;
    } finally {
      syncing = false;
      _cancel = false;
      note = null;
      progress = null;
      _lastRun = DateTime.now();
      _notify();
    }
  }

  // ---------------------------------------------------------------- músicas

  /// Faz o destino ter as mesmas músicas da origem: move o que está fora do lugar,
  /// copia o que falta e só no fim apaga o que sobra.
  Future<_FileOutcome> _mirrorFiles(
    String serial,
    SyncPlan plan, {
    required PhoneState? state,
  }) async {
    final adb = _adb!;
    final toPhone = plan.direction == SyncDirection.pcToPhone;
    final m = plan.mirror;
    final out = _FileOutcome();

    final total =
        m.copy.fold<int>(0, (a, f) => a + (f.size > 0 ? f.size : 1)) +
        m.moves.length +
        m.remove.length;
    var done = 0;
    double? fraction() => total == 0 ? null : done / total;

    // 1. Arquivos fora do lugar vão para um nome provisório (assim uma troca de
    //    lugares entre dois arquivos não pisa em nenhum deles)...
    final staged = <(String, MirrorMove)>[];
    for (final (i, mv) in m.moves.indexed) {
      _checkCancel();
      _progress(
        'Reorganizando ${i + 1} de ${m.moves.length}: ${p.posix.basename(mv.targetKey)}',
        fraction(),
      );
      try {
        if (toPhone) {
          final tmp = '/sdcard/Music/.resonance-move-$i';
          await adb.shell(
            serial,
            'mkdir -p ${shQuote('/sdcard/Music')} && mv -f ${shQuote(mv.file.path)} ${shQuote(tmp)}',
          );
          staged.add((tmp, mv));
          if (mv.file.path.startsWith('/sdcard/Music/')) {
            out.removed.add(mv.file.path.substring(8));
          }
        } else {
          final tmp = p.join(musicDir.path, '.resonance-move-$i');
          await _move(File(mv.file.path), tmp);
          staged.add((tmp, mv));
        }
      } on AdbException {
        out.failed++;
      } on FileSystemException {
        out.failed++;
      }
      done++;
    }

    // 2. ...copia o que falta (para um arquivo temporário e só então para o
    //    lugar: um envio interrompido nunca deixa uma música pela metade)...
    final staging = state != null
        ? '$_syncDir/upload.part'
        : '/data/local/tmp/resonance-upload.part';
    final partial = File(p.join(stateDir.path, 'pull.part'));
    var streak = 0;
    for (var i = 0; i < m.copy.length; i++) {
      _checkCancel();
      final f = m.copy[i];
      _progress(
        '${toPhone ? 'Enviando' : 'Trazendo'} ${i + 1} de ${m.copy.length}: ${p.posix.basename(f.key)}',
        fraction(),
      );
      try {
        if (toPhone) {
          final dest = '/sdcard/${f.key}';
          await adb.push(serial, f.path, staging);
          await adb.shell(
            serial,
            'mkdir -p ${shQuote(p.posix.dirname(dest))} && mv -f ${shQuote(staging)} ${shQuote(dest)}',
          );
          out.scan.add(f.key);
        } else {
          final target = _pcPathFor(f.key);
          if (target == null) {
            throw const FileSystemException('caminho inválido');
          }
          await stateDir.create(recursive: true);
          await adb.pull(serial, f.path, partial.path);
          await Directory(p.dirname(target)).create(recursive: true);
          await _move(partial, target);
        }
        out.copied++;
        streak = 0;
      } on AdbException {
        out.failed++;
        if (++streak >= 3) rethrow; // provavelmente o cabo saiu
      } on FileSystemException {
        out.failed++;
      }
      done += f.size > 0 ? f.size : 1;
    }
    _checkCancel();

    // 3. ...apaga o que o destino tem a mais (só se nada falhou: sem uma cópia
    //    segura, apagar poderia perder música)...
    if (m.remove.isNotEmpty && out.failed > 0) out.removalsSkipped = true;
    if (m.remove.isNotEmpty && out.failed == 0) {
      if (toPhone) {
        const chunk = 25;
        for (var i = 0; i < m.remove.length; i += chunk) {
          _checkCancel();
          final part = m.remove.skip(i).take(chunk).toList();
          _progress(
            'Apagando do celular: ${i + part.length} de ${m.remove.length}',
            fraction(),
          );
          await adb.shell(
            serial,
            'rm -f ${part.map((f) => shQuote(f.path)).join(' ')}',
          );
          for (final f in part) {
            if (f.path.startsWith('/sdcard/Music/')) {
              out.removed.add(f.path.substring(8));
            }
          }
          out.removedCount += part.length;
          done += part.length;
        }
      } else {
        for (final (i, f) in m.remove.indexed) {
          _checkCancel();
          _progress(
            'Apagando do computador: ${i + 1} de ${m.remove.length}',
            fraction(),
          );
          try {
            await File(f.path).delete();
            out.removedCount++;
          } on FileSystemException {
            out.failed++;
          }
          done++;
        }
        _pruneEmptyFolders();
      }
    }

    // 4. ...e põe os arquivos movidos no lugar certo.
    for (final (tmp, mv) in staged) {
      try {
        if (toPhone) {
          final dest = '/sdcard/${mv.targetKey}';
          await adb.shell(
            serial,
            'mkdir -p ${shQuote(p.posix.dirname(dest))} && mv -f ${shQuote(tmp)} ${shQuote(dest)}',
          );
          out.scan.add(mv.targetKey);
        } else {
          final target = _pcPathFor(mv.targetKey);
          if (target == null) {
            throw const FileSystemException('caminho inválido');
          }
          await Directory(p.dirname(target)).create(recursive: true);
          await _move(File(tmp), target);
        }
        out.moved++;
      } on AdbException {
        out.failed++;
      } on FileSystemException {
        out.failed++;
      }
    }
    if (toPhone && m.remove.isNotEmpty && out.failed == 0) {
      // Pastas que ficaram vazias (o celular não precisa delas).
      try {
        await adb.shell(
          serial,
          'find /sdcard/Music -mindepth 1 -type d -empty -delete 2>/dev/null; true',
        );
      } on AdbException {
        // só estética
      }
    }
    return out;
  }

  /// Apaga as subpastas de Music que ficaram vazias (nunca a própria Music).
  void _pruneEmptyFolders() {
    try {
      final dirs =
          musicDir
              .listSync(recursive: true, followLinks: false)
              .whereType<Directory>()
              .toList()
            ..sort((a, b) => b.path.length.compareTo(a.path.length));
      for (final d in dirs) {
        if (d.listSync().isEmpty) d.deleteSync();
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------------ dados

  File get _incomingLocal => File(p.join(stateDir.path, incomingFile));

  /// Troca os dados do celular pelos do computador. Devolve o resultado, ou null
  /// se o app do celular não respondeu (vai aplicar quando for aberto).
  Future<SyncResult?> _pushData(
    String serial, {
    required bool sendData,
    required _FileOutcome files,
    required bool launchApp,
  }) async {
    final adb = _adb!;
    final data = app.userData;
    if (sendData) {
      await adb.shell(
        serial,
        'rm -rf ${shQuote('$_syncDir/$coversFolder')}; mkdir -p ${shQuote('$_syncDir/$coversFolder')}',
      );
      for (final e in data.edits.values) {
        final cover = e.coverPath;
        if (cover == null || !File(cover).existsSync()) continue;
        await adb.push(
          serial,
          cover,
          '$_syncDir/$coversFolder/${p.basename(cover)}',
        );
      }
    }
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await stateDir.create(recursive: true);
    await _incomingLocal.writeAsString(
      jsonEncode(
        SyncIncoming(
          syncId: id,
          kind: SyncKind.apply,
          data: sendData ? data : null,
          scan: files.scan,
          removed: files.removed,
          added: files.copied,
        ),
      ),
    );
    final result = await _request(serial, id, launchApp: launchApp);
    if (result != null && result.status == SyncResult.error) {
      throw AdbException(
        'O celular recusou o pedido: ${result.message ?? 'erro desconhecido'}',
      );
    }
    return result;
  }

  /// Traz os dados do celular e passa a ter exatamente eles.
  Future<SyncResult?> _pullData(
    String serial, {
    required bool launchApp,
  }) async {
    final adb = _adb!;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await stateDir.create(recursive: true);
    await _incomingLocal.writeAsString(
      jsonEncode(SyncIncoming(syncId: id, kind: SyncKind.export)),
    );
    final result = await _request(serial, id, launchApp: launchApp);
    if (result == null) return null;
    if (result.status == SyncResult.error) {
      throw AdbException(
        'O celular recusou o pedido: ${result.message ?? 'erro desconhecido'}',
      );
    }
    final raw = await _readJson(serial, exportFile);
    if (raw == null) {
      throw const AdbException('O celular não entregou os dados.');
    }
    // Capas personalizadas: vêm para uma pasta temporária e depois para a definitiva.
    final coversDir = app.coversDir;
    final inbox = Directory(p.join(stateDir.path, 'covers_in'));
    if (await inbox.exists()) await inbox.delete(recursive: true);
    await inbox.create(recursive: true);
    final names = (await adb.shell(
      serial,
      'ls -1 ${shQuote('$_syncDir/$coversFolder')} 2>/dev/null; true',
    )).split(RegExp(r'\r?\n')).map((n) => n.trim()).where((n) => n.isNotEmpty);
    for (final name in names) {
      await adb.pull(
        serial,
        '$_syncDir/$coversFolder/$name',
        p.join(inbox.path, name),
      );
    }
    if (coversDir != null) {
      await Directory(coversDir).create(recursive: true);
      for (final f in inbox.listSync().whereType<File>()) {
        await f.copy(p.join(coversDir, p.basename(f.path)));
      }
    }
    await inbox.delete(recursive: true);
    await app.importUserData(
      userDataFromJson(
        raw,
        coverPath: coversDir == null ? null : (n) => p.join(coversDir, n),
      ),
    );
    await adb.shell(
      serial,
      'rm -rf ${shQuote('$_syncDir/$coversFolder')} ${shQuote('$_syncDir/$exportFile')}',
    );
    return result;
  }

  /// Entrega [_incomingLocal] ao celular e espera a resposta ([id]).
  Future<SyncResult?> _request(
    String serial,
    String id, {
    required bool launchApp,
  }) async {
    final adb = _adb!;
    await adb.shell(serial, 'rm -f ${shQuote('$_syncDir/$resultFile')}');
    await adb.push(serial, _incomingLocal.path, '$_syncDir/$incomingFile');
    _progress('Aguardando o Resonance no celular…');
    if (!await _wake(serial, launchApp: launchApp)) return null;
    return _waitFor(() => _readResult(serial, id), resultTimeout);
  }

  Future<void> _launch(String serial) => _adb!.shell(
    serial,
    'am start -n $syncPackage/.MainActivity -a $syncAction',
  );

  /// Avisa o app do celular. Aberto, ele recebe um broadcast (sem vir para a
  /// frente); fechado, só é aberto se [launchApp]. Diz se o app foi avisado.
  Future<bool> _wake(String serial, {required bool launchApp}) async {
    final out = await _adb!.shell(
      serial,
      'am broadcast -a $syncAction -p $syncPackage',
    );
    if (RegExp(r'result=1\b').hasMatch(out)) return true;
    if (!launchApp) return false;
    await _launch(serial);
    return true;
  }

  Future<T?> _waitFor<T>(Future<T?> Function() fn, Duration timeout) async {
    final until = DateTime.now().add(timeout);
    while (true) {
      final v = await fn();
      if (v != null) return v;
      if (DateTime.now().isAfter(until)) return null;
      _checkCancel();
      await Future<void>.delayed(waitStep);
    }
  }

  Future<Map<String, dynamic>?> _readJson(String serial, String name) async {
    final out = await _adb!.shell(
      serial,
      'cat ${shQuote('$_syncDir/$name')} 2>/dev/null; true',
    );
    if (out.trim().isEmpty) return null;
    try {
      return (jsonDecode(out) as Map).cast<String, dynamic>();
    } catch (_) {
      return null; // sendo escrito agora
    }
  }

  Future<PhoneState?> _readPhoneState(String serial) async {
    final j = await _readJson(serial, phoneStateFile);
    return j == null ? null : PhoneState.fromJson(j);
  }

  Future<SyncResult?> _readResult(String serial, String id) async {
    final j = await _readJson(serial, resultFile);
    if (j == null) return null;
    final r = SyncResult.fromJson(j);
    return r.syncId == id ? r : null;
  }

  // ---------------------------------------------------------------- listagens

  /// Músicas do celular: pasta Music (com subpastas) e as baixadas pelo app.
  Future<List<SyncFile>> _listPhone(String serial) async {
    const music = '/sdcard/Music';
    const downloads = '/sdcard/$phoneDownloadsFolder';
    final out = await _adb!.shell(
      serial,
      "find $music -type f -exec stat -c '%s %n' {} + 2>/dev/null; "
      "find $downloads -maxdepth 1 -type f -exec stat -c '%s %n' {} + 2>/dev/null; true",
    );
    return parsePhoneListing(out);
  }

  List<SyncFile> _pcFiles() => [
    for (final t in app.tracks)
      if (t.uri.startsWith('file:'))
        SyncFile(key: t.key, size: t.size, path: Uri.parse(t.uri).toFilePath()),
  ];

  Future<String?> _md5Local(SyncFile f) async {
    try {
      return '${await md5.bind(File(f.path).openRead()).first}';
    } catch (_) {
      return null;
    }
  }

  Future<String?> _md5Phone(String serial, SyncFile f) async {
    try {
      final out = await _adb!.shell(serial, 'md5sum ${shQuote(f.path)}');
      final hash = out.trim().split(RegExp(r'\s+')).first.toLowerCase();
      return RegExp(r'^[0-9a-f]{32}$').hasMatch(hash) ? hash : null;
    } on AdbException {
      return null;
    }
  }

  /// Caminho na pasta Music do computador para a chave [key] (`Music/a/b.mp3`).
  String? _pcPathFor(String key) {
    final rest = key.startsWith('Music/') ? key.substring(6) : key;
    final parts = rest.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty || parts.any((s) => s == '..' || s == '.')) return null;
    return p.joinAll([musicDir.path, ...parts]);
  }

  Future<void> _move(File from, String to) async {
    try {
      await from.rename(to);
    } on FileSystemException {
      // outro disco: copia e apaga
      await from.copy(to);
      await from.delete();
    }
  }

  // ------------------------------------------------------------------- base

  File _baseFile(String serial) => File(
    p.join(
      stateDir.path,
      'base-${serial.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.json',
    ),
  );

  /// Como os dados ficaram ao fim da última sincronização confirmada com o aparelho:
  /// permite não trocar de novo o que nenhum dos lados mudou.
  Future<_Base?> _loadBase(String serial) async {
    try {
      final j = jsonDecode(await _baseFile(serial).readAsString()) as Map;
      return _Base(j['hash'] as String, (j['revision'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveBase(String serial, _Base base) async {
    await stateDir.create(recursive: true);
    await _baseFile(
      serial,
    ).writeAsString(jsonEncode({'hash': base.hash, 'revision': base.revision}));
  }
}

class _Base {
  const _Base(this.hash, this.revision);
  final String hash;
  final int revision;
}

class _FileOutcome {
  int copied = 0;
  int moved = 0;
  int removedCount = 0;
  int failed = 0;
  bool removalsSkipped = false;

  /// Caminhos (relativos ao armazenamento interno) que o app do celular deve
  /// indexar / esquecer.
  final List<String> scan = [];
  final List<String> removed = [];
}

/// Interpreta a listagem `tamanho caminho` do celular e devolve as músicas com
/// a mesma chave que o app do celular dá a elas.
List<SyncFile> parsePhoneListing(String out) {
  const music = '/sdcard/Music/';
  const downloads = '/sdcard/$phoneDownloadsFolder/';
  final byKey = <String, SyncFile>{};
  for (var line in const LineSplitter().convert(out)) {
    if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
    final space = line.indexOf(' ');
    if (space <= 0) continue;
    final size = int.tryParse(line.substring(0, space));
    final path = line.substring(space + 1);
    if (size == null) continue;
    final ext = p.posix.extension(path).replaceFirst('.', '').toLowerCase();
    String? key;
    if (path.startsWith(music)) {
      final rest = path.substring(music.length);
      // Pastas e arquivos ocultos não entram na biblioteca do celular.
      if (rest.split('/').any((s) => s.startsWith('.'))) continue;
      if (!desktopAudioExtensions.contains(ext)) continue;
      key = 'Music/$rest';
    } else if (path.startsWith(downloads)) {
      final name = path.substring(downloads.length);
      if (name.contains('/') || ext != 'mp3') continue;
      key = 'Music/Downloads/$name';
    }
    if (key == null) continue;
    byKey.putIfAbsent(
      key.toLowerCase(),
      () => SyncFile(key: key!, size: size, path: path),
    );
  }
  return byKey.values.toList();
}

/// Lado do computador da sincronização com o celular pela depuração USB.
///
/// Envia ao celular as músicas que ele ainda não tem (sem duplicar), opcionalmente
/// traz as que só estão nele, e junta as playlists dos dois lados. Com a
/// sincronização automática ligada, roda sozinha quando o celular é conectado e
/// de novo quando algo muda com ele conectado.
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

class PhoneSyncReport {
  const PhoneSyncReport({
    required this.device,
    required this.at,
    this.pushed = 0,
    this.pulled = 0,
    this.alreadyThere = 0,
    this.failed = 0,
    this.playlistsPc = 0,
    this.playlistsPhone = 0,
    this.pending = false,
    this.playlistsSkipped = false,
  });

  final String device;
  final DateTime at;
  final int pushed;
  final int pulled;

  /// Músicas do computador que o celular já tinha (não foram enviadas de novo).
  final int alreadyThere;
  final int failed;
  final int playlistsPc;
  final int playlistsPhone;

  /// O app do celular ainda não aplicou as playlists (vai aplicar ao abrir).
  final bool pending;

  /// O app do celular nunca foi aberto com esta versão: playlists ficaram de fora.
  final bool playlistsSkipped;

  bool get changedSomething =>
      pushed > 0 || pulled > 0 || playlistsPc > 0 || playlistsPhone > 0;

  String get summary {
    String n(int v, String one, String many) => v == 1 ? '1 $one' : '$v $many';
    final parts = [
      if (pushed > 0) n(pushed, 'música enviada', 'músicas enviadas'),
      if (pulled > 0) n(pulled, 'música trazida', 'músicas trazidas'),
      if (playlistsPhone > 0)
        n(
          playlistsPhone,
          'playlist atualizada no celular',
          'playlists atualizadas no celular',
        ),
      if (playlistsPc > 0)
        n(
          playlistsPc,
          'playlist atualizada no computador',
          'playlists atualizadas no computador',
        ),
    ];
    var text = parts.isEmpty
        ? 'Tudo em dia com $device.'
        : '${parts.join(', ')}.'.replaceFirstMapped(
            RegExp('^.'),
            (m) => m[0]!.toUpperCase(),
          );
    if (failed > 0) {
      text += ' ${n(failed, 'música falhou', 'músicas falharam')}.';
    }
    if (pending) {
      text += ' As playlists entram no celular quando você abrir o Resonance.';
    }
    if (playlistsSkipped) {
      text += ' Abra o Resonance no celular uma vez e sincronize de novo para levar as playlists.';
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

  /// Sincronizar sozinho ao conectar o celular (e quando algo muda com ele conectado).
  bool autoSync = false;

  /// Também trazer para o computador as músicas que só existem no celular.
  bool pullFromPhone = false;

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

  File get _settingsFile => File(p.join(stateDir.path, 'settings.json'));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ------------------------------------------------------------------ ajustes

  Future<void> start() async {
    try {
      final raw = jsonDecode(await _settingsFile.readAsString()) as Map;
      autoSync = raw['auto'] == true;
      pullFromPhone = raw['pull'] == true;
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
        jsonEncode({'auto': autoSync, 'pull': pullFromPhone}),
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

  Future<void> setPullFromPhone(bool v) async {
    pullFromPhone = v;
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
        await _run(d, launchApp: false, automatic: true);
      } else {
        _pendingSig = sig;
      }
    } catch (_) {
      // a próxima volta tenta de novo
    } finally {
      _ticking = false;
    }
  }

  Future<String> _signature(String serial) async {
    var h = 0;
    for (final t in app.tracks) {
      h = Object.hash(h, t.key, t.size);
    }
    for (final pl in app.playlists) {
      h = Object.hash(h, pl.id, pl.name, Object.hashAll(pl.keys));
    }
    final state = await _readPhoneState(serial);
    return '$h|${state?.revision}';
  }

  /// Sincroniza agora com o celular conectado.
  Future<PhoneSyncReport?> syncNow() async {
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
    return _run(d, launchApp: true, automatic: false);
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
  }) async {
    final adb = _adb!;
    final s = d.serial;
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

      var state = await _readPhoneState(s);
      if (state == null && launchApp) {
        _progress('Abrindo o Resonance no celular…');
        await _launch(s);
        state = await _waitFor(() => _readPhoneState(s), stateTimeout);
      }
      _checkCancel();

      _progress('Comparando as bibliotecas…');
      final phoneFiles = await _listPhone(s);
      final pcFiles = _pcFiles();
      final match = await matchLibraries(
        pc: pcFiles,
        phone: phoneFiles,
        pcHash: _md5Local,
        phoneHash: (f) => _md5Phone(s, f),
        pull: pullFromPhone,
      );
      _checkCancel();

      final total = [
        ...match.toPush,
        ...match.toPull,
      ].fold<int>(0, (a, c) => a + (c.file.size > 0 ? c.file.size : 1));
      var done = 0;
      var failed = 0;
      var streak = 0;

      // Envia ao celular: primeiro para um arquivo temporário, depois move para
      // o lugar. Um envio interrompido nunca deixa uma música pela metade em Music/.
      final staging = state != null
          ? '$_syncDir/upload.part'
          : '/data/local/tmp/resonance-upload.part';
      final pushed = <String>[];
      for (var i = 0; i < match.toPush.length; i++) {
        _checkCancel();
        final c = match.toPush[i];
        _progress(
          'Enviando ${i + 1} de ${match.toPush.length}: ${p.basename(c.file.path)}',
          total == 0 ? null : done / total,
        );
        try {
          final dest = '/sdcard/${c.targetKey}';
          await adb.push(s, c.file.path, staging);
          await adb.shell(
            s,
            'mkdir -p ${shQuote(p.posix.dirname(dest))} && mv -f ${shQuote(staging)} ${shQuote(dest)}',
          );
          pushed.add(c.targetKey);
          streak = 0;
        } on AdbException {
          failed++;
          if (++streak >= 3) rethrow; // provavelmente o cabo saiu
        }
        done += c.file.size > 0 ? c.file.size : 1;
      }

      // Traz do celular (opcional).
      final pulled = <String>{};
      final partial = File(p.join(stateDir.path, 'pull.part'));
      for (var i = 0; i < match.toPull.length; i++) {
        _checkCancel();
        final c = match.toPull[i];
        _progress(
          'Trazendo ${i + 1} de ${match.toPull.length}: ${p.posix.basename(c.file.path)}',
          total == 0 ? null : done / total,
        );
        try {
          final target = _pcPathFor(c.targetKey);
          if (target != null && !File(target).existsSync()) {
            await stateDir.create(recursive: true);
            await adb.pull(s, c.file.path, partial.path);
            await Directory(p.dirname(target)).create(recursive: true);
            await _move(partial, target);
            pulled.add(c.file.key);
          }
          streak = 0;
        } on AdbException {
          failed++;
          if (++streak >= 3) rethrow;
        } on FileSystemException {
          failed++;
        }
        done += c.file.size > 0 ? c.file.size : 1;
      }
      _checkCancel();

      // Playlists.
      var playlistsPc = 0;
      var playlistsPhone = 0;
      var pending = false;
      if (state != null) {
        _progress('Sincronizando as playlists…');
        final base = await _loadBase(s);
        final onPhone = {for (final f in phoneFiles) f.key, ...pushed};
        final pullTargets = {for (final c in match.toPull) c.file.key};
        final merge = mergePlaylists(
          pc: app.playlists,
          phone: state.playlists,
          base: base,
          toCanonical: (k) => match.pcToPhone[k] ?? k,
          toPc: (k) {
            if (pullTargets.contains(k) && !pulled.contains(k)) return null;
            return match.phoneToPc[k];
          },
          phoneHas: onPhone.contains,
        );
        playlistsPc = merge.pcChanged;
        playlistsPhone = merge.phoneChanged;
        if (merge.pcChanged > 0) await app.replacePlaylists(merge.pc);

        if (merge.phoneChanged > 0 || pushed.isNotEmpty) {
          final id = DateTime.now().microsecondsSinceEpoch.toString();
          final local = File(p.join(stateDir.path, incomingFile));
          await stateDir.create(recursive: true);
          await local.writeAsString(
            jsonEncode(
              SyncIncoming(
                syncId: id,
                baseRevision: state.revision,
                playlists: merge.phone,
                scan: pushed,
                added: pushed.length,
              ),
            ),
          );
          await adb.shell(s, 'rm -f ${shQuote('$_syncDir/$resultFile')}');
          await adb.push(s, local.path, '$_syncDir/$incomingFile');
          _progress('Aguardando o Resonance no celular…');
          SyncResult? result;
          if (await _wake(s, launchApp: launchApp)) {
            result = await _waitFor(() => _readResult(s, id), resultTimeout);
          }
          if (result == null) {
            pending = true;
          } else if (result.status == SyncResult.applied) {
            await _saveBase(s, merge.base);
          }
        } else {
          await _saveBase(s, merge.base);
        }
      }

      if (pulled.isNotEmpty) unawaited(app.scan());
      final report = PhoneSyncReport(
        device: d.label,
        at: DateTime.now(),
        pushed: pushed.length,
        pulled: pulled.length,
        alreadyThere: pcFiles.length - match.toPush.length,
        failed: failed,
        playlistsPc: playlistsPc,
        playlistsPhone: playlistsPhone,
        pending: pending,
        playlistsSkipped: state == null,
      );
      lastReport = report;
      if (!automatic || report.changedSomething || report.playlistsSkipped) {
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
      _notify();
    }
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

  File _baseFile(String serial) => File(
    p.join(
      stateDir.path,
      'base-${serial.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.json',
    ),
  );

  Future<SyncBase> _loadBase(String serial) async {
    try {
      final raw = jsonDecode(await _baseFile(serial).readAsString());
      return SyncBase.fromJson((raw as Map).cast<String, dynamic>());
    } catch (_) {
      return const SyncBase();
    }
  }

  Future<void> _saveBase(String serial, SyncBase base) async {
    await stateDir.create(recursive: true);
    await _baseFile(serial).writeAsString(jsonEncode(base));
  }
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

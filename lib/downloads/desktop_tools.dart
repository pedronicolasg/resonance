/// yt-dlp, FFmpeg e Deno no computador: usa os instalados; o que faltar é baixado das
/// publicações oficiais no GitHub, com o SHA-256 conferido, para a pasta do app.
///
/// A soma vem da mesma publicação do arquivo: protege contra download corrompido, não
/// contra uma publicação adulterada na origem.
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

class ToolException implements Exception {
  const ToolException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Release {
  const Release(this.url, this.sumsUrl, {this.archive = false});
  final String url;
  final String sumsUrl;
  final bool archive;
  String get fileName => Uri.parse(url).pathSegments.last;
}

const _ytDlp = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download';
const _ffmpeg =
    'https://github.com/yt-dlp/FFmpeg-Builds/releases/latest/download';
const _deno = 'https://github.com/denoland/deno/releases/latest/download';

/// O que baixar para [tool] em cada sistema; null = não há fonte oficial.
/// [os] é `Platform.operatingSystem`.
Release? releaseFor(String tool, String os, {required bool arm}) {
  switch (tool) {
    case 'yt-dlp':
      final name = switch (os) {
        'windows' => 'yt-dlp.exe',
        'macos' => 'yt-dlp_macos',
        _ => arm ? 'yt-dlp_linux_aarch64' : 'yt-dlp_linux',
      };
      return Release('$_ytDlp/$name', '$_ytDlp/SHA2-256SUMS');
    case 'deno':
      final target = switch (os) {
        'windows' => 'x86_64-pc-windows-msvc',
        'macos' => arm ? 'aarch64-apple-darwin' : 'x86_64-apple-darwin',
        _ => arm ? 'aarch64-unknown-linux-gnu' : 'x86_64-unknown-linux-gnu',
      };
      final url = '$_deno/deno-$target.zip';
      return Release(url, '$url.sha256sum', archive: true);
    case 'ffmpeg':
      if (os == 'macos') return null;
      final name = os == 'windows'
          ? 'ffmpeg-master-latest-win64-gpl.zip'
          : 'ffmpeg-master-latest-${arm ? 'linuxarm64' : 'linux64'}-gpl.tar.xz';
      return Release(
        '$_ffmpeg/$name',
        '$_ffmpeg/checksums.sha256',
        archive: true,
      );
  }
  return null;
}

/// Soma esperada de [fileName] num arquivo de somas (formato `sha256sum` ou `Get-FileHash`).
String? expectedSha256(String sums, String fileName) {
  final hex = RegExp(r'\b[0-9a-fA-F]{64}\b');
  final lines = sums.split('\n');
  for (final line in lines) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length == 2 && parts[1].replaceFirst('*', '') == fileName) {
      return parts[0].toLowerCase();
    }
  }
  // Arquivo de uma soma só (Deno): vale a única que houver.
  final all = hex.allMatches(sums).toList();
  return all.length == 1 ? all.single.group(0)!.toLowerCase() : null;
}

class ToolPaths {
  const ToolPaths({
    required this.ytDlp,
    required this.ffmpegDir,
    required this.deno,
  });
  final String ytDlp;
  final String ffmpegDir;
  final String deno;
}

class DesktopTools {
  DesktopTools(this.dir, {Map<String, String>? environment})
    : _env = environment ?? Platform.environment;

  /// Pasta das ferramentas baixadas pelo app.
  final String dir;
  final Map<String, String> _env;

  String _exe(String name) => Platform.isWindows ? '$name.exe' : name;

  String? installed(String name) {
    final path = _env['PATH'] ?? _env['Path'] ?? '';
    final folders = [
      ...path.split(Platform.isWindows ? ';' : ':'),
      // Apps abertos pela interface do macOS/Linux não herdam o PATH do terminal.
      if (!Platform.isWindows) ...[
        '/opt/homebrew/bin',
        '/usr/local/bin',
        '${_env['HOME']}/.local/bin',
      ],
    ];
    for (final folder in folders) {
      if (folder.isEmpty) continue;
      final file = File(p.join(folder, _exe(name)));
      if (file.existsSync()) return file.path;
    }
    return null;
  }

  String? _managed(String name) {
    final file = File(p.join(dir, _exe(name)));
    return file.existsSync() ? file.path : null;
  }

  /// Caminhos prontos para uso, baixando o que faltar.
  Future<ToolPaths> ensure({
    required void Function(String note) onNote,
    required bool Function() cancelled,
  }) async {
    var ytDlp = installed('yt-dlp');
    final own = _managed('yt-dlp');
    // Uma cópia própria só existe se faltava ou se a instalada envelheceu: vale a mais nova.
    if (own != null &&
        (ytDlp == null ||
            (await _version(own)).compareTo(await _version(ytDlp)) > 0)) {
      ytDlp = own;
    }
    ytDlp ??= await fetch('yt-dlp', onNote: onNote, cancelled: cancelled);

    var ffmpeg = installed('ffmpeg');
    if (ffmpeg == null || installed('ffprobe') == null) {
      ffmpeg = _managed('ffmpeg') != null && _managed('ffprobe') != null
          ? _managed('ffmpeg')
          : await fetch('ffmpeg', onNote: onNote, cancelled: cancelled);
    }

    final deno =
        installed('deno') ??
        _managed('deno') ??
        await fetch('deno', onNote: onNote, cancelled: cancelled);
    return ToolPaths(ytDlp: ytDlp, ffmpegDir: p.dirname(ffmpeg!), deno: deno);
  }

  /// adb (Android platform-tools) já disponível: no PATH, no Android SDK ou na
  /// pasta do app. Null se não houver.
  String? findAdb() {
    final installedAdb = installed('adb');
    if (installedAdb != null) return installedAdb;
    final home = _env['HOME'] ?? _env['USERPROFILE'] ?? '';
    final sdks = [
      _env['ANDROID_HOME'],
      _env['ANDROID_SDK_ROOT'],
      if (_env['LOCALAPPDATA'] != null)
        p.join(_env['LOCALAPPDATA']!, 'Android', 'Sdk'),
      if (home.isNotEmpty) ...[
        p.join(home, 'Library', 'Android', 'sdk'),
        p.join(home, 'Android', 'Sdk'),
      ],
    ];
    for (final sdk in sdks) {
      if (sdk == null || sdk.isEmpty) continue;
      final file = File(p.join(sdk, 'platform-tools', _exe('adb')));
      if (file.existsSync()) return file.path;
    }
    final own = File(p.join(dir, 'platform-tools', _exe('adb')));
    return own.existsSync() ? own.path : null;
  }

  /// adb pronto para uso; baixa o platform-tools oficial do Google se faltar.
  Future<String> ensureAdb({
    required void Function(String note) onNote,
    required bool Function() cancelled,
  }) async {
    final found = findAdb();
    if (found != null) return found;
    final os = switch (Platform.operatingSystem) {
      'windows' => 'windows',
      'macos' => 'darwin',
      _ => 'linux',
    };
    final url =
        'https://dl.google.com/android/repository/platform-tools-latest-$os.zip';
    onNote('Baixando o adb (Android platform-tools)…');
    await Directory(dir).create(recursive: true);
    final work = await Directory(dir).createTemp('baixando-');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final file = File(p.join(work.path, 'platform-tools.zip'));
      final response = await _get(client, url);
      final sink = file.openWrite();
      var received = 0;
      var shown = -1;
      try {
        await for (final chunk in response) {
          if (cancelled()) throw const ToolException('cancelado');
          sink.add(chunk);
          received += chunk.length;
          final mb = received ~/ (1024 * 1024);
          if (mb != shown) onNote('Baixando o adb… ${shown = mb} MB');
        }
      } finally {
        await sink.close();
      }
      onNote('Instalando o adb…');
      await _extract(file.path, work.path);
      final extracted = Directory(p.join(work.path, 'platform-tools'));
      if (!extracted.existsSync()) {
        throw const ToolException('O pacote do adb veio incompleto.');
      }
      final target = Directory(p.join(dir, 'platform-tools'));
      if (target.existsSync()) target.deleteSync(recursive: true);
      await extracted.rename(target.path);
      final adb = p.join(target.path, _exe('adb'));
      if (!Platform.isWindows) await Process.run('chmod', ['+x', adb]);
      return adb;
    } on SocketException catch (e) {
      throw ToolException('getaddrinfo: ${e.message}');
    } finally {
      client.close(force: true);
      try {
        work.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  Future<String> _version(String exe) async {
    try {
      return '${(await Process.run(exe, ['--version'])).stdout}'.trim();
    } on ProcessException {
      return '';
    }
  }

  Future<bool> _isArm() async =>
      !Platform.isWindows &&
      RegExp('aarch64|arm64')
          .hasMatch('${(await Process.run('uname', ['-m'])).stdout}');

  /// Baixa a publicação oficial de [tool], confere a soma e instala em [dir].
  Future<String> fetch(
    String tool, {
    required void Function(String note) onNote,
    required bool Function() cancelled,
  }) async {
    final release = releaseFor(
      tool,
      Platform.operatingSystem,
      arm: await _isArm(),
    );
    if (release == null) {
      throw ToolException(
        'Instale o $tool e tente de novo: brew install $tool',
      );
    }
    onNote('Baixando $tool…');
    await Directory(dir).create(recursive: true);
    final work = await Directory(dir).createTemp('baixando-');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final sums = await (await _get(
        client,
        release.sumsUrl,
      )).transform(const SystemEncoding().decoder).join();
      final expected = expectedSha256(sums, release.fileName);
      if (expected == null) {
        throw ToolException(
          'Sem soma de verificação para ${release.fileName}.',
        );
      }

      final file = File(p.join(work.path, release.fileName));
      final response = await _get(client, release.url);
      final sink = file.openWrite();
      var received = 0;
      var shown = -1;
      try {
        await for (final chunk in response) {
          if (cancelled()) throw const ToolException('cancelado');
          sink.add(chunk);
          received += chunk.length;
          final mb = received ~/ (1024 * 1024);
          if (mb != shown) onNote('Baixando $tool… ${shown = mb} MB');
        }
      } finally {
        await sink.close();
      }
      if ('${await sha256.bind(file.openRead()).first}' != expected) {
        throw ToolException(
          'O download do $tool veio corrompido (SHA-256 não confere).',
        );
      }

      final names = tool == 'ffmpeg' ? ['ffmpeg', 'ffprobe'] : [tool];
      if (release.archive) {
        onNote('Instalando $tool…');
        await _extract(file.path, work.path);
      }
      final found = work.listSync(recursive: true).whereType<File>().toList();
      for (final name in names) {
        final source = release.archive
            ? found.firstWhere((f) => p.basename(f.path) == _exe(name))
            : file;
        final target = p.join(dir, _exe(name));
        await source.rename(target);
        if (!Platform.isWindows) await Process.run('chmod', ['+x', target]);
      }
      return p.join(dir, _exe(names.first));
    } on SocketException catch (e) {
      throw ToolException('getaddrinfo: ${e.message}'); // vira "sem conexão"
    } finally {
      client.close(force: true);
      try {
        work.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  Future<HttpClientResponse> _get(HttpClient client, String url) async {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    if (response.statusCode != 200) {
      throw ToolException('HTTP ${response.statusCode} ao baixar $url');
    }
    return response;
  }

  Future<void> _extract(String archive, String into) async {
    final ProcessResult result;
    if (Platform.isWindows) {
      // O tar do Windows (bsdtar) abre zip; um tar do Git no PATH não abriria.
      final tar = p.join(
        _env['SystemRoot'] ?? r'C:\Windows',
        'System32',
        'tar.exe',
      );
      result = await Process.run(tar, ['-xf', archive, '-C', into]);
    } else if (Platform.isLinux && archive.endsWith('.zip')) {
      result = await Process.run('unzip', ['-q', archive, '-d', into]);
    } else {
      result = await Process.run('tar', ['-xf', archive, '-C', into]);
    }
    if (result.exitCode != 0) {
      throw ToolException('Não foi possível descompactar: ${result.stderr}');
    }
  }
}

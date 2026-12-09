import 'package:flutter/services.dart';

class LibraryException implements Exception {
  const LibraryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Acesso aos dados nativos. A implementação real só consulta Music/ (ver MainActivity.kt).
abstract class LibrarySource {
  Future<bool> hasPermission();
  Future<bool> requestPermission();

  /// Mapas brutos do MediaStore. O repositório revalida cada item.
  Future<List<Map<dynamic, dynamic>>> queryMusic();

  /// Caminho (cache privado do app) da capa da faixa, ou null.
  Future<String?> artworkPath(int trackId);

  /// Abre o seletor de imagens do sistema e salva a escolhida (redimensionada)
  /// no armazenamento privado do app com o nome [fileName]. Null se cancelado.
  /// Só imagens: o app nunca importa áudio de outras pastas.
  Future<String?> pickCover(String fileName);

  /// Abre o seletor de arquivos e devolve o TEXTO de um .lrc/.txt escolhido
  /// (nada é copiado para disco). Null se cancelado.
  Future<String?> pickLyrics();

  Future<String> manufacturer();
  Future<void> openAppSettings();
  Future<void> openBatterySettings();

  /// Atualiza o widget da tela inicial (faixa atual e estado).
  Future<void> updateWidget({
    required String title,
    required String artist,
    required bool playing,
  });

  /// Ação com que o app foi aberto por um atalho ("shuffle", "resume"), uma vez só.
  Future<String?> takeLaunchAction();

  /// Eventos vindos do Android: 'libraryChanged' (MediaStore mudou) e
  /// 'launch:' seguido da ação (atalho acionado com o app aberto).
  set eventHandler(void Function(String event)? handler);
}

class MethodChannelLibrarySource implements LibrarySource {
  MethodChannelLibrarySource() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'libraryChanged':
          _handler?.call('libraryChanged');
        case 'launchAction':
          _handler?.call('launch:${call.arguments}');
      }
      return null;
    });
  }

  static const _channel = MethodChannel('br.resonance/library');
  void Function(String event)? _handler;

  @override
  set eventHandler(void Function(String event)? handler) => _handler = handler;

  @override
  Future<bool> hasPermission() async =>
      (await _channel.invokeMethod<bool>('hasPermission')) ?? false;

  @override
  Future<bool> requestPermission() async =>
      (await _channel.invokeMethod<bool>('requestPermission')) ?? false;

  @override
  Future<List<Map<dynamic, dynamic>>> queryMusic() async {
    try {
      final list = await _channel.invokeListMethod<Map<dynamic, dynamic>>(
        'queryMusic',
      );
      return list ?? const [];
    } on PlatformException catch (e) {
      throw LibraryException(e.message ?? 'Falha ao ler a pasta Music.');
    }
  }

  @override
  Future<String?> artworkPath(int trackId) async {
    try {
      return await _channel.invokeMethod<String>('artwork', {'id': trackId});
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String?> pickCover(String fileName) async {
    try {
      return await _channel.invokeMethod<String>('pickCover', {
        'name': fileName,
      });
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String?> pickLyrics() async {
    try {
      return await _channel.invokeMethod<String>('pickLyrics');
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String> manufacturer() async =>
      (await _channel.invokeMethod<String>('manufacturer')) ?? '';

  @override
  Future<void> openAppSettings() => _channel.invokeMethod('openAppSettings');

  @override
  Future<void> openBatterySettings() =>
      _channel.invokeMethod('openBatterySettings');

  @override
  Future<void> updateWidget({
    required String title,
    required String artist,
    required bool playing,
  }) async {
    try {
      await _channel.invokeMethod('updateWidget', {
        'title': title,
        'artist': artist,
        'playing': playing,
      });
    } on PlatformException {
      // widget é opcional
    } on MissingPluginException {
      // sem implementação nativa (testes)
    }
  }

  @override
  Future<String?> takeLaunchAction() async {
    try {
      return await _channel.invokeMethod<String>('takeLaunchAction');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// Traduz a saída de erro do yt-dlp em mensagens para o usuário.
library;

final _extraction = RegExp(
  r'SABR|HTTP Error 403|Forbidden|PO.?Token|Unable to extract|nsig|Signature|'
  r'Requested format is not available|player response|Precondition check failed|missing a url',
  caseSensitive: false,
);
final _network = RegExp(
  r'Unable to resolve|getaddrinfo|Temporary failure|Network is unreachable|timed out|'
  r'Connection (reset|refused|aborted)|No address associated',
  caseSensitive: false,
);
final _unavailable = RegExp(
  r'Video unavailable|Private video|members-only|confirm your age|not available in your country|'
  r'has been removed|Sign in to confirm',
  caseSensitive: false,
);

/// Só as linhas de erro: avisos do yt-dlp citam SABR mesmo quando a causa é outra.
String _errorsOnly(String raw) {
  final lines = raw.split('\n').where((l) => l.startsWith('ERROR')).join('\n');
  return lines.isEmpty ? raw : lines;
}

/// Falhas que se repetiriam em todas as faixas de uma playlist.
bool isFatalError(String raw) {
  final e = _errorsOnly(raw);
  return _network.hasMatch(e) ||
      e.contains('No space left') ||
      raw.startsWith('SETUP: ');
}

/// Falhas que um yt-dlp mais novo pode resolver (SABR, PO token, 403, mudança no site).
bool isExtractionError(String raw) {
  final e = _errorsOnly(raw);
  return !_unavailable.hasMatch(e) &&
      !_network.hasMatch(e) &&
      _extraction.hasMatch(e);
}

String friendlyDownloadError(String raw) {
  // Falha ao preparar as ferramentas (computador): a mensagem já é para o usuário.
  if (raw.startsWith('SETUP: ') && !_network.hasMatch(raw)) {
    return raw.substring(7);
  }
  final e = _errorsOnly(raw);
  if (_unavailable.hasMatch(e)) {
    return 'Este vídeo não está disponível para download (privado, removido ou restrito).';
  }
  if (_network.hasMatch(e)) {
    return 'Sem conexão com o YouTube. Verifique a internet e tente de novo.';
  }
  if (_extraction.hasMatch(e)) {
    return 'O YouTube recusou o download (SABR/403). Tente de novo mais tarde.';
  }
  if (e.contains('No space left')) return 'Sem espaço no aparelho.';
  return 'Não foi possível baixar este link. Tente de novo.';
}

enum PlaylistLink {
  /// Um vídeo só.
  none,

  /// Um vídeo aberto dentro de uma playlist: o usuário escolhe.
  optional,

  /// O link é da própria playlist.
  only,
}

/// "Mix" automático (list=RD…) não tem fim: conta como vídeo avulso.
PlaylistLink playlistLink(String input) {
  final uri = Uri.tryParse(youtubeUrl(input) ?? '');
  final list = uri?.queryParameters['list'];
  if (list == null || list.isEmpty) return PlaylistLink.none;
  if (uri!.path == '/playlist') return PlaylistLink.only;
  return list.startsWith('RD') ? PlaylistLink.none : PlaylistLink.optional;
}

/// Aceita só links do YouTube (o resto do app não usa a rede).
/// Devolve o link em https ou null.
String? youtubeUrl(String input) {
  final match = RegExp(r'https?://\S+')
      .firstMatch(input.trim()); // "Compartilhar" traz texto junto
  final uri = match == null ? null : Uri.tryParse(match.group(0)!);
  if (uri == null) return null;
  const hosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
    'youtu.be',
  };
  return hosts.contains(uri.host.toLowerCase())
      ? uri.replace(scheme: 'https').toString()
      : null;
}

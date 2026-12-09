/// Regra de escopo do RESONANCE: somente o volume interno primário, pasta Music/
/// e suas subpastas. Toda faixa passa por aqui antes de entrar na biblioteca.
library;

const String musicRootFolder = 'Music';
const String primaryVolume = 'external_primary';

/// Texto mostrado ao usuário para dizer onde ficam as músicas. No desktop, o
/// [DesktopLibrarySource] troca pelo caminho real da pasta Music do usuário.
String musicDisplayPath = 'Armazenamento Interno/Music/';

/// `relativePath` no formato do MediaStore (ex.: `Music/`, `Music/Rock/`).
bool isInsideMusicFolder({
  required String? relativePath,
  required String? volume,
}) {
  if (relativePath == null || volume != primaryVolume) return false;
  final normalized = relativePath.replaceAll('\\', '/');
  if (normalized.startsWith('/')) return false;
  final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return false;
  if (segments.first.toLowerCase() != musicRootFolder.toLowerCase()) {
    return false;
  }
  return !segments.any((s) => s == '.' || s == '..');
}

/// Content URIs aceitas: somente as do MediaStore.
bool isMediaStoreUri(String uri) => uri.startsWith('content://media/');

/// URIs aceitas no desktop: somente arquivos locais (`file:`).
bool isFileUri(String uri) => uri.startsWith('file:///');

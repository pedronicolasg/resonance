import 'models.dart';

/// Tudo o que o usuário constrói dentro do RESONANCE e que não está nos arquivos
/// de música: playlists, favoritas, contadores, edições de metadados (com capas
/// personalizadas), letras e bubbles salvas. É o conteúdo do banco SQLite e também o que a
/// sincronização com o celular transporta.
class UserData {
  const UserData({
    this.playlists = const [],
    this.favorites = const {},
    this.stats = const {},
    this.edits = const {},
    this.lyrics = const {},
    this.bubbles = const {},
  });

  final List<Playlist> playlists;
  final Set<String> favorites;
  final Map<String, PlayStat> stats;
  final Map<String, TrackEdit> edits;
  final Map<String, String> lyrics;

  /// Bubbles salvas de cada faixa, na ordem em que foram criadas.
  final Map<String, List<SavedBubble>> bubbles;

  bool get isEmpty =>
      playlists.isEmpty &&
      favorites.isEmpty &&
      stats.isEmpty &&
      edits.isEmpty &&
      lyrics.isEmpty &&
      bubbles.isEmpty;
}

import 'app_database.dart';
import 'preferences_store.dart';

/// Migra o formato antigo (JSON em `shared_preferences`, até a 2.2) para o SQLite
/// e só então apaga o antigo. Se algo falhar no meio, o formato antigo continua
/// intacto e a migração roda de novo na próxima abertura (ela soma sem duplicar).
/// Devolve true se havia o que migrar.
Future<bool> migrateLegacyData(PreferencesStore prefs, UserStore db) async {
  final legacy = prefs.readLegacyData();
  if (legacy == null) return false;
  await db.merge(legacy);
  await prefs.clearLegacyData();
  return true;
}

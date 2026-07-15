/// Sync-Backend-Konfiguration — kommt per `--dart-define` (kein Secret im Repo).
/// Werte stammen aus der self-host-Provisionierung ([self-host/README.md]).
///
/// Solange **nicht alle drei** gesetzt sind, bleibt Sync AUS (Phase-1-Verhalten:
/// rein lokal, kein `db.connect()`). Konfiguriert ≠ live: der tatsächliche
/// Sync-Start (AP-4) verlangt ZUSÄTZLICH einen entsperrten E2EE-Cipher, damit nur
/// Chiffrat das Gerät verlässt (Implementierung §9).
class SyncConfig {
  const SyncConfig._();

  /// Basis-URL des self-hosted Supabase (GoTrue/PostgREST), z. B.
  /// `https://sync.example.eu`.
  static const supabaseUrl = String.fromEnvironment('DISPONERE_SUPABASE_URL');

  /// Öffentlicher anon-Key (mit dem JWT_SECRET signiertes JWT der Rolle `anon`).
  static const supabaseAnonKey =
      String.fromEnvironment('DISPONERE_SUPABASE_ANON_KEY');

  /// PowerSync-Service-URL, z. B. `https://sync.example.eu/powersync`.
  static const powersyncUrl = String.fromEnvironment('DISPONERE_POWERSYNC_URL');

  /// True, wenn alle drei Werte gesetzt sind. Default (ohne dart-define): false
  /// → Sync bleibt aus.
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      powersyncUrl.isNotEmpty;
}

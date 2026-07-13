import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Die Phase-1-Platzhalter-User-ID. Alle Entitäten (categories/recordings/
/// statements/tasks) wurden in Phase 1 unter diesem festen Wert gespeichert.
/// AP-0 löst das auf: eine stabile, geräteübergreifende User-ID ersetzt sie;
/// Bestands-Zeilen werden einmalig umgeschrieben (siehe
/// [JournalRepository.migrateLocalUserId]). Der Wert bleibt als Migrations-
/// Quelle und als Test-/Fallback-Default erhalten. Siehe [[design-mockup-and-data-model]].
const kLegacyLocalUserId = 'local';

/// Erzeugt und persistiert eine stabile, geräteübergreifend gedachte User-ID.
///
/// Phase-2-Zwischenstand (AP-0): Ohne Backend/Auth wird die ID beim Erst-Setup
/// lokal als UUID v4 erzeugt und im verschlüsselten Secure Storage gehalten —
/// dasselbe Muster wie DB-Schlüssel/Onboarding/Sprache. Sie ist NICHT geheim
/// (sie wandert später als Klartext-Metadatum in den Sync — nur Inhalt wird
/// verschlüsselt), liegt aber der Einheitlichkeit halber im Secure Storage.
///
/// Später (AP-3 Auth, AP-6 QR-Kopplung, AP-5 Recovery) wird dieselbe ID an den
/// Account gebunden bzw. auf gekoppelte Geräte mitgereicht, damit alle Geräte
/// eines Nutzers dieselben Zeilen ziehen.
class UserIdentityStore {
  static const _kUserId = 'disponere_user_id_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _uuid = Uuid();

  /// Liest die gespeicherte User-ID oder erzeugt sie beim ersten Aufruf.
  /// Wirft nicht: schlägt Secure Storage fehl (selten), fällt sie auf eine
  /// frisch erzeugte, nur für diesen Prozess gültige ID zurück — besser als
  /// ein Start-Crash. Persistenz ist best-effort.
  Future<String> getOrCreate() async {
    try {
      final existing = await _storage.read(key: _kUserId);
      if (existing != null && existing.isNotEmpty) return existing;
    } catch (_) {/* unten neu erzeugen */}
    final id = _uuid.v4();
    try {
      await _storage.write(key: _kUserId, value: id);
    } catch (_) {/* best-effort — Persistenz optional, Prozess-ID bleibt gültig */}
    return id;
  }
}

/// Die aktive, stabile User-ID der laufenden App-Session.
///
/// Wird in `main()` aus dem [UserIdentityStore] geladen und hier per
/// `overrideWithValue` injiziert — analog `languageInitProvider`/
/// `themeSettingsInitProvider` (kein async in den Consumer-Providern nötig).
///
/// Der Default ist bewusst [kLegacyLocalUserId]: In der App überschreibt
/// `main()` ihn IMMER mit der echten persistierten ID; in Widget-/Repo-Tests,
/// die Fixtures unter `'local'` seeden, ist der Default genau richtig, sodass
/// AP-0 keinen Test-Umbau erzwingt.
final currentUserIdProvider = Provider<String>((_) => kLegacyLocalUserId);

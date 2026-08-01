import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Die **eine** Konfiguration des Schlüsselspeichers.
///
/// Hier liegen die sensibelsten Werte der App — allen voran der SQLCipher-Schlüssel
/// ([kDbKeyAlias] in `core/db/database.dart`), ohne den die Datenbank nur Chiffrat
/// ist. Auf Android bedeutet `encryptedSharedPreferences: true`, dass die Werte in
/// `EncryptedSharedPreferences` (AES über den Android-Keystore) landen statt im
/// Klartext-XML.
///
/// **Warum eine gemeinsame Konstante:** Die Konfiguration lag an sechs Stellen als
/// Kopie (DB-Schlüssel, User-Identität, App-Sprache, Seed-Sprache, Theme,
/// Onboarding). Jede künftige Härtung — andere Optionen, iOS-Accessibility,
/// Migration auf ein anderes Backend — hätte an sechs Stellen nachgezogen werden
/// müssen, und die eine übersehene wäre still die schwächste geblieben.
/// Anforderung: `openspec/specs/geraete-datensicherheit/spec.md`
/// → „Einheitlich konfigurierter Schlüsselspeicher".
///
/// **Hinweis:** Der Inhalt dieses Speichers ist vom Android-Backup ausgenommen
/// (`allowBackup="false"` + `data_extraction_rules.xml`) — sonst wanderte der
/// DB-Schlüssel gemeinsam mit der Datenbank in ein Google-Konto. Siehe
/// `docs/konzept/Sicherheits-Register.md` (S-0).
const FlutterSecureStorage kSecureStore = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);

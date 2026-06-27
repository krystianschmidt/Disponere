// Test-DB-Helfer: öffnet eine ECHTE PowerSync-DB, aber UNVERSCHLÜSSELT und ohne
// Plugins (kein path_provider, kein secure_storage). Damit kann das echte
// PowerSync-Repo gegen dieselben Contract-Tests laufen wie das In-Memory-Repo.
//
// Bewusste Entscheidung: Verschlüsselung (SQLCipher) ist im Host-`flutter test`
// die bekannte Stolperstelle — wir lassen sie hier WEG. Die DB-Crypto wird
// stattdessen auf dem Gerät verifiziert (integration_test / echter App-Flow).
// In der App selbst bleibt die Verschlüsselung immer an (siehe
// lib/core/db/database.dart, Architektur-Regel „nie unverschlüsselt").

import 'dart:io';

import 'package:disponere/core/db/schema.dart';
import 'package:path/path.dart' as p;
import 'package:powersync/powersync.dart';

/// Öffnet eine frische, unverschlüsselte PowerSync-DB in einem Temp-Verzeichnis.
/// Gibt DB + Aufräum-Closure zurück. Kein `connect()` (offline, wie Phase 1).
Future<({PowerSyncDatabase db, Future<void> Function() cleanup})>
    openUnencryptedTestDatabase() async {
  final dir = await Directory.systemTemp.createTemp('disponere_test_');
  final path = p.join(dir.path, 'test.db');

  final db = PowerSyncDatabase(schema: kSchema, path: path);
  await db.initialize();

  Future<void> cleanup() async {
    await db.close();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  return (db: db, cleanup: cleanup);
}

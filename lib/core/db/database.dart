import 'dart:math' as math;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';

import 'schema.dart';

const _keyAlias = 'disponere_db_key';
const _storage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);

Future<PowerSyncDatabase> openEncryptedDatabase() async {
  final key = await _getOrCreateKey();
  final dir = await getApplicationDocumentsDirectory();
  final path = p.join(dir.path, 'disponere.db');

  // PowerSync v2: EncryptionOptions(key:) im Haupt-Package (kein powersync_sqlcipher)
  // Benötigt hooks.user_defines.sqlite3.source: sqlite3mc in pubspec.yaml
  final db = PowerSyncDatabase(
    schema: kSchema,
    path: path,
    encryption: EncryptionOptions(key: key),
  );
  await db.initialize();
  // Kein db.connect() in Phase 1 — bewusst offline.
  // TODO(phase2): db.connect() für Multi-Device-Sync + app-seitige E2EE VOR dem
  //   Sync (nur Chiffrat verlässt das Gerät). Siehe docs/Implementierung_Phase2.
  return db;
}

Future<String> _getOrCreateKey() async {
  final existing = await _storage.read(key: _keyAlias);
  if (existing != null) return existing;

  // Zufälliger 32-Byte-Schlüssel (256 bit) via dart:math Random.secure()
  // Kein Passphrasen-Dialog in Phase 1; Argon2id kommt mit E2EE in Phase 2
  final rng = math.Random.secure();
  final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  await _storage.write(key: _keyAlias, value: hex);
  return hex;
}

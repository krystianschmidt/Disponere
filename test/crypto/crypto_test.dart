// AP-1 Crypto-Layer — Ring-1-Tests ohne Sync/Backend (Implementierung §7 AP-1).
// Prüft die Schlüssel-Hierarchie end-to-end gegen die ECHTE libsodium:
// Inhalt-Round-trip, Passphrase-Wechsel (nur DEK re-wrap), Recovery-Entsperrung.
//
// Lädt die native libsodium im Host-`flutter test` nicht (wie beim PowerSync-Repo
// auf Windows-Host möglich), werden die Tests SAUBER ÜBERSPRUNGEN statt rot — die
// Verifikation läuft dann am Gerät (integration_test/crypto_real_test.dart).

import 'dart:convert';

import 'package:disponere/core/crypto/sodium_key_manager.dart';
import 'package:disponere/domain/models/crypto_vault.dart';
import 'package:disponere/domain/services/content_cipher.dart';
import 'package:disponere/domain/services/key_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

void main() {
  SodiumSumo? sodium;

  setUpAll(() async {
    try {
      sodium = await SodiumSumoInit.init();
    } catch (_) {
      sodium = null; // Host ohne native Lib → Tests überspringen.
    }
  });

  // INTERACTIVE-Kosten für schnelle Tests (Produktion nutzt MODERATE).
  KeyManager? km() {
    final s = sodium;
    if (s == null) return null;
    final pw = s.crypto.pwhash;
    return SodiumKeyManager(s,
        kdfParams: KdfParams(
            opsLimit: pw.opsLimitInteractive,
            memLimit: pw.memLimitInteractive));
  }

  const to = Timeout(Duration(seconds: 60));

  test('Inhalt round-trip: encrypt→decrypt, frische Nonce, Manipulation wirft',
      () async {
    final manager = km();
    if (manager == null) {
      markTestSkipped('libsodium nicht im Host-Test ladbar (Gerät verifiziert).');
      return;
    }
    final setup = await manager.createVault('meine-passphrase');
    final cipher =
        await manager.unlockWithPassphrase(setup.vault, 'meine-passphrase');

    const plain = 'Heute war ein ruhiger Tag. äöü ß é à';
    final blob1 = cipher.encrypt(plain);
    final blob2 = cipher.encrypt(plain);
    expect(cipher.decrypt(blob1), plain);
    expect(blob1, isNot(blob2),
        reason: 'frische Nonce → gleiches Klartext ≠ gleiches Chiffrat');

    expect(() => cipher.decrypt(_tamper(blob1)),
        throwsA(isA<CryptoException>()));
    cipher.dispose();
    expect(() => cipher.encrypt('x'), throwsStateError); // nach dispose
  }, timeout: to);

  test(
      'Passphrase-Wechsel: nur DEK re-wrap, Daten lesbar, alte Passphrase sperrt aus',
      () async {
    final manager = km();
    if (manager == null) {
      markTestSkipped('libsodium nicht im Host-Test ladbar.');
      return;
    }
    final setup = await manager.createVault('alt-pass');
    final c1 = await manager.unlockWithPassphrase(setup.vault, 'alt-pass');
    final blob = c1.encrypt('geheimer Eintrag');
    c1.dispose();

    final newVault = await manager.changePassphrase(setup.vault,
        oldPassphrase: 'alt-pass', newPassphrase: 'neu-pass');

    // Neue Passphrase entsperrt DENSELBEN DEK → altes Chiffrat weiter lesbar
    // (die Daten wurden NICHT neu verschlüsselt).
    final c2 = await manager.unlockWithPassphrase(newVault, 'neu-pass');
    expect(c2.decrypt(blob), 'geheimer Eintrag');
    c2.dispose();

    // Alte Passphrase gilt fürs neue Vault nicht mehr; falsche wirft generell.
    expect(() => manager.unlockWithPassphrase(newVault, 'alt-pass'),
        throwsA(isA<CryptoException>()));
    expect(() => manager.unlockWithPassphrase(setup.vault, 'falsch'),
        throwsA(isA<CryptoException>()));
  }, timeout: to);

  test('Recovery-Key entsperrt denselben DEK; falscher Key wirft', () async {
    final manager = km();
    if (manager == null) {
      markTestSkipped('libsodium nicht im Host-Test ladbar.');
      return;
    }
    final setup = await manager.createVault('pass');
    final viaPass = await manager.unlockWithPassphrase(setup.vault, 'pass');
    final blob = viaPass.encrypt('Stromrechnung bezahlen');
    viaPass.dispose();

    final viaRecovery =
        await manager.unlockWithRecoveryKey(setup.vault, setup.recoveryKey);
    expect(viaRecovery.decrypt(blob), 'Stromrechnung bezahlen');
    viaRecovery.dispose();

    // Recovery-Key ist tolerant gegen Formatierung (Leerzeichen/Kleinbuchstaben).
    final messy = setup.recoveryKey.replaceAll('-', ' ').toLowerCase();
    final viaMessy = await manager.unlockWithRecoveryKey(setup.vault, messy);
    expect(viaMessy.decrypt(blob), 'Stromrechnung bezahlen');
    viaMessy.dispose();

    // Ein falscher (aber formal gültiger) Recovery-Key wirft.
    final wrong =
        (setup.recoveryKey[0] == '0' ? '1' : '0') + setup.recoveryKey.substring(1);
    expect(() => manager.unlockWithRecoveryKey(setup.vault, wrong),
        throwsA(isA<CryptoException>()));
  }, timeout: to);

  test('Vault überlebt JSON-Serialisierung', () async {
    final manager = km();
    if (manager == null) {
      markTestSkipped('libsodium nicht im Host-Test ladbar.');
      return;
    }
    final setup = await manager.createVault('pass');
    final restored =
        EncryptedVault.fromJsonString(setup.vault.toJsonString());
    final c = await manager.unlockWithPassphrase(restored, 'pass');
    final blob = c.encrypt('x');
    expect(c.decrypt(blob), 'x');
    c.dispose();
  }, timeout: to);
}

/// Kippt ein Ciphertext-Byte → Poly1305-MAC schlägt fehl.
String _tamper(String b64) {
  final bytes = base64.decode(b64);
  bytes[bytes.length - 1] ^= 0xFF;
  return base64.encode(bytes);
}

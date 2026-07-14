// AP-1 Crypto-Layer am ECHTEN Gerät (Implementierung §7 AP-1 / §9 „.so-Falle").
// Prüft, dass (a) die native libsodium auf arm64 lädt und (b) die Schlüssel-
// Hierarchie end-to-end trägt: Inhalt-Round-trip, Passphrase-Wechsel (nur DEK
// re-wrap), Recovery-Entsperrung. Läuft mit MODERATE-Argon2id (Default) und misst
// dabei die reale Ableitungsdauer am Geräte-Floor.
//
// Ausführen:
//   flutter test integration_test/crypto_real_test.dart -d <device-id>

import 'dart:convert';

import 'package:disponere/core/crypto/sodium_key_manager.dart';
import 'package:disponere/domain/services/content_cipher.dart';
import 'package:disponere/domain/services/key_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late final SodiumSumo sodium;
  setUpAll(() async {
    // Die eigentliche „.so-Falle": lädt libsodium.so auf arm64?
    sodium = await SodiumSumoInit.init();
  });

  test('AP-1: Schlüssel-Hierarchie end-to-end (echte libsodium, MODERATE Argon2id)',
      () async {
    final KeyManager km = SodiumKeyManager(sodium); // Default = MODERATE

    // Setup + Entsperren, mit Zeitmessung der Argon2id-Ableitung am Gerät.
    final sw = Stopwatch()..start();
    final setup = await km.createVault('meine-passphrase');
    final tCreate = sw.elapsedMilliseconds;
    sw
      ..reset()
      ..start();
    final cipher =
        await km.unlockWithPassphrase(setup.vault, 'meine-passphrase');
    final tUnlock = sw.elapsedMilliseconds;
    // ignore: avoid_print
    print('[AP-1] Argon2id MODERATE @ Gerät: createVault=${tCreate}ms '
        'unlock=${tUnlock}ms · recovery="${setup.recoveryKey}"');

    // (1) Inhalt round-trip + frische Nonce + Manipulation wirft.
    const plain = 'Heute war ein ruhiger Tag. äöü ß é à';
    final b1 = cipher.encrypt(plain);
    final b2 = cipher.encrypt(plain);
    expect(cipher.decrypt(b1), plain);
    expect(b1, isNot(b2), reason: 'frische Nonce');
    final tampered = base64.decode(b1);
    tampered[tampered.length - 1] ^= 0xFF;
    expect(() => cipher.decrypt(base64.encode(tampered)),
        throwsA(isA<CryptoException>()));
    cipher.dispose();

    // (2) Passphrase-Wechsel: nur DEK re-wrap → alte Daten bleiben lesbar.
    final c1 = await km.unlockWithPassphrase(setup.vault, 'meine-passphrase');
    final blob = c1.encrypt('geheimer Eintrag');
    c1.dispose();
    final v2 = await km.changePassphrase(setup.vault,
        oldPassphrase: 'meine-passphrase', newPassphrase: 'neu-pass');
    final c2 = await km.unlockWithPassphrase(v2, 'neu-pass');
    expect(c2.decrypt(blob), 'geheimer Eintrag');
    c2.dispose();
    expect(() => km.unlockWithPassphrase(v2, 'meine-passphrase'),
        throwsA(isA<CryptoException>()));

    // (3) Recovery-Key entsperrt denselben DEK.
    final rec =
        await km.unlockWithRecoveryKey(setup.vault, setup.recoveryKey);
    expect(rec.decrypt(blob), 'geheimer Eintrag');
    rec.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}

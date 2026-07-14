import 'dart:convert';
import 'dart:typed_data';

import 'package:disponere/core/crypto/sodium_content_cipher.dart';
import 'package:disponere/domain/models/crypto_vault.dart';
import 'package:disponere/domain/services/content_cipher.dart';
import 'package:disponere/domain/services/key_manager.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

/// libsodium-Implementierung der Schlüssel-Hierarchie (Implementierung §5):
/// - KEK aus Passphrase via `crypto_pwhash` (Argon2id).
/// - DEK = `crypto_secretbox_keygen` (32 Byte), zweifach gewrappt
///   (Passphrase-KEK + Recovery-Key) via `crypto_secretbox_easy`.
///
/// „Wrapped" = `base64(nonce ++ ciphertext)`, frische Nonce je Wrap.
class SodiumKeyManager implements KeyManager {
  /// [kdfParams] übersteuert die Argon2id-Kosten (Default MODERATE). Zweck:
  /// Tests fahren INTERACTIVE (schnell), und die Geräte-Kalibrierung
  /// (Implementierung §5.3) kann sie hier einhängen, ohne die Klasse zu ändern.
  SodiumKeyManager(this._sodium, {KdfParams? kdfParams})
      : _kdfOverride = kdfParams;

  final SodiumSumo _sodium;
  final KdfParams? _kdfOverride;

  @override
  Future<KeySetupResult> createVault(String passphrase) async {
    final sb = _sodium.crypto.secretBox;
    final pw = _sodium.crypto.pwhash;

    final dek = sb.keygen();
    try {
      // Passphrase-Wrapper (Argon2id-KEK, frisches Salt).
      final salt = _sodium.randombytes.buf(pw.saltBytes);
      final kdf = _defaultKdf();
      final wrappedPass = _withKek(passphrase, salt, kdf, (kek) => _wrap(dek, kek));

      // Recovery-Wrapper (256-bit Zufalls-Key, direkt als Wrapping-Key).
      final recoveryBytes = _sodium.randombytes.buf(sb.keyBytes);
      final recKey = SecureKey.fromList(_sodium, recoveryBytes);
      final String wrappedRec;
      try {
        wrappedRec = _wrap(dek, recKey);
      } finally {
        recKey.dispose();
      }

      final vault = EncryptedVault(
        argon2Salt: base64.encode(salt),
        wrappedDekPassphrase: wrappedPass,
        wrappedDekRecovery: wrappedRec,
        kdfParams: kdf,
      );
      final result =
          KeySetupResult(vault: vault, recoveryKey: _encodeRecovery(recoveryBytes));
      _zero(recoveryBytes);
      return result;
    } finally {
      dek.dispose();
    }
  }

  @override
  Future<ContentCipher> unlockWithPassphrase(
      EncryptedVault vault, String passphrase) async {
    final dek = _withKek(
      passphrase,
      base64.decode(vault.argon2Salt),
      vault.kdfParams,
      (kek) => _unwrap(vault.wrappedDekPassphrase, kek),
    );
    return SodiumContentCipher(_sodium, dek);
  }

  @override
  Future<ContentCipher> unlockWithRecoveryKey(
      EncryptedVault vault, String recoveryKey) async {
    final bytes = _decodeRecovery(recoveryKey);
    final recKey = SecureKey.fromList(_sodium, bytes);
    _zero(bytes);
    final SecureKey dek;
    try {
      dek = _unwrap(vault.wrappedDekRecovery, recKey);
    } finally {
      recKey.dispose();
    }
    return SodiumContentCipher(_sodium, dek);
  }

  @override
  Future<EncryptedVault> changePassphrase(
    EncryptedVault vault, {
    required String oldPassphrase,
    required String newPassphrase,
  }) async {
    // DEK mit alter Passphrase holen …
    final dek = _withKek(
      oldPassphrase,
      base64.decode(vault.argon2Salt),
      vault.kdfParams,
      (kek) => _unwrap(vault.wrappedDekPassphrase, kek),
    );
    try {
      // … und mit neuer Passphrase (frisches Salt) neu wrappen. Daten unberührt,
      // Recovery-Wrapper bleibt gültig (gleicher DEK).
      final newSalt = _sodium.randombytes.buf(_sodium.crypto.pwhash.saltBytes);
      final newKdf = _defaultKdf();
      final wrappedPass =
          _withKek(newPassphrase, newSalt, newKdf, (kek) => _wrap(dek, kek));
      return vault.copyWith(
        argon2Salt: base64.encode(newSalt),
        wrappedDekPassphrase: wrappedPass,
        kdfParams: newKdf,
      );
    } finally {
      dek.dispose();
    }
  }

  // ── Interna ────────────────────────────────────────────────────────────────

  KdfParams _defaultKdf() {
    // MODERATE als Start (Implementierung §5.3) — auf dem Geräte-Floor messen und
    // ggf. justieren. Die Werte werden im Vault gespeichert (Migrations-tauglich).
    if (_kdfOverride != null) return _kdfOverride;
    final pw = _sodium.crypto.pwhash;
    return KdfParams(
        opsLimit: pw.opsLimitModerate, memLimit: pw.memLimitModerate);
  }

  /// Leitet die KEK aus [passphrase] (+ [salt], [kdf]) ab, ruft [use] damit und
  /// entsorgt die KEK garantiert. `use` liefert das Ergebnis (Wrap/Unwrap).
  T _withKek<T>(
      String passphrase, Uint8List salt, KdfParams kdf, T Function(SecureKey) use) {
    final kek = _sodium.crypto.pwhash.call(
      outLen: _sodium.crypto.secretBox.keyBytes,
      password: Int8List.fromList(utf8.encode(passphrase)),
      salt: salt,
      opsLimit: kdf.opsLimit,
      memLimit: kdf.memLimit,
      alg: CryptoPwhashAlgorithm.argon2id13,
    );
    try {
      return use(kek);
    } finally {
      kek.dispose();
    }
  }

  /// Wrappt den [dek] mit [wrappingKey] → `base64(nonce ++ ciphertext)`.
  String _wrap(SecureKey dek, SecureKey wrappingKey) {
    final sb = _sodium.crypto.secretBox;
    final nonce = _sodium.randombytes.buf(sb.nonceBytes);
    final cipher = dek.runUnlockedSync((dekBytes) => sb.easy(
          message: Uint8List.fromList(dekBytes),
          nonce: nonce,
          key: wrappingKey,
        ));
    final blob = Uint8List(nonce.length + cipher.length)
      ..setAll(0, nonce)
      ..setAll(nonce.length, cipher);
    return base64.encode(blob);
  }

  /// Kehrt [_wrap] um → DEK als [SecureKey]. Wirft [CryptoException] bei falschem
  /// Wrapping-Key/Manipulation.
  SecureKey _unwrap(String wrapped, SecureKey wrappingKey) {
    final sb = _sodium.crypto.secretBox;
    final Uint8List bytes;
    try {
      bytes = base64.decode(wrapped);
    } catch (_) {
      throw const CryptoException('Ungültiger Wrapper (kein Base64)');
    }
    if (bytes.length < sb.nonceBytes + sb.macBytes) {
      throw const CryptoException('Wrapper zu kurz');
    }
    final nonce = Uint8List.sublistView(bytes, 0, sb.nonceBytes);
    final cipher = Uint8List.sublistView(bytes, sb.nonceBytes);
    final Uint8List dekBytes;
    try {
      dekBytes = sb.openEasy(cipherText: cipher, nonce: nonce, key: wrappingKey);
    } catch (_) {
      throw const CryptoException(
          'Entsperren fehlgeschlagen (falsche Passphrase oder Recovery-Key)');
    }
    final dek = SecureKey.fromList(_sodium, dekBytes);
    _zero(dekBytes);
    return dek;
  }

  void _zero(Uint8List b) {
    for (var i = 0; i < b.length; i++) {
      b[i] = 0;
    }
  }

  /// Recovery-Key als lesbare Hex-Gruppen (`ABCD-EF01-…`). Einfach + robust
  /// round-trip-bar. Hübschere BIP39-/Base32-Darstellung ist AP-5-UX. `TODO(ap5)`.
  static String _encodeRecovery(Uint8List bytes) {
    final hex = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join().toUpperCase();
    final groups = <String>[];
    for (var i = 0; i < hex.length; i += 4) {
      groups.add(hex.substring(i, i + 4));
    }
    return groups.join('-');
  }

  /// Kehrt [_encodeRecovery] um; tolerant gegen Groß/Klein, Leerzeichen, Striche.
  static Uint8List _decodeRecovery(String s) {
    final hex = s.replaceAll(RegExp('[^0-9a-fA-F]'), '');
    if (hex.isEmpty || hex.length.isOdd) {
      throw const CryptoException('Recovery-Key: ungültige Länge');
    }
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }
}

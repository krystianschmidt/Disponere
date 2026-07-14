import 'dart:convert';

import 'package:disponere/domain/services/content_cipher.dart';

/// Reversibler Test-Ersatz für [ContentCipher] — KEINE echte Krypto (die ist in
/// AP-1 am Gerät verifiziert). Zweck: die Verdrahtung des
/// `EncryptedJournalRepository` host-testbar machen (libsodium lädt am Host nicht).
///
/// „Verschlüsseln" = Base64 (reversibel, Ergebnis ≠ Klartext); [decrypt] wirft
/// [CryptoException] bei ungültigem Input — genug, um Round-trip, „Chiffrat
/// at-rest" und tolerantes Lesen zu prüfen.
class FakeContentCipher implements ContentCipher {
  bool _disposed = false;

  @override
  String encrypt(String plaintext) {
    _ensureUsable();
    return base64.encode(utf8.encode(plaintext));
  }

  @override
  String decrypt(String blob) {
    _ensureUsable();
    try {
      return utf8.decode(base64.decode(blob));
    } catch (_) {
      throw const CryptoException('Fake: ungültiges Chiffrat');
    }
  }

  @override
  void dispose() => _disposed = true;

  void _ensureUsable() {
    if (_disposed) throw StateError('FakeContentCipher nach dispose()');
  }
}

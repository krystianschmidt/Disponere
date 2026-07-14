import 'dart:convert';
import 'dart:typed_data';

import 'package:disponere/domain/services/content_cipher.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

/// libsodium-`crypto_secretbox` (XSalsa20-Poly1305) gegen den DEK. Blob-Format:
/// `base64(nonce ++ ciphertext)` — die Nonce reist selbstbeschreibend mit, damit
/// keine separate Spalte nötig ist. Frische Nonce pro [encrypt] (nie recyceln —
/// Nonce-Wiederverwendung bricht die Vertraulichkeit, Implementierung §9).
class SodiumContentCipher implements ContentCipher {
  SodiumContentCipher(this._sodium, this._dek);

  final SodiumSumo _sodium;
  final SecureKey _dek; // 32 Byte, nativ speichergeschützt
  bool _disposed = false;

  @override
  String encrypt(String plaintext) {
    _ensureUsable();
    final sb = _sodium.crypto.secretBox;
    final nonce = _sodium.randombytes.buf(sb.nonceBytes);
    final cipher = sb.easy(
      message: Uint8List.fromList(utf8.encode(plaintext)),
      nonce: nonce,
      key: _dek,
    );
    final blob = Uint8List(nonce.length + cipher.length)
      ..setAll(0, nonce)
      ..setAll(nonce.length, cipher);
    return base64.encode(blob);
  }

  @override
  String decrypt(String blob) {
    _ensureUsable();
    final sb = _sodium.crypto.secretBox;
    final Uint8List bytes;
    try {
      bytes = base64.decode(blob);
    } catch (_) {
      throw const CryptoException('Ungültiger Blob (kein Base64)');
    }
    if (bytes.length < sb.nonceBytes + sb.macBytes) {
      throw const CryptoException('Blob zu kurz');
    }
    final nonce = Uint8List.sublistView(bytes, 0, sb.nonceBytes);
    final cipher = Uint8List.sublistView(bytes, sb.nonceBytes);
    try {
      final plain =
          sb.openEasy(cipherText: cipher, nonce: nonce, key: _dek);
      return utf8.decode(plain);
    } catch (_) {
      throw const CryptoException(
          'Entschlüsselung fehlgeschlagen (falscher Schlüssel oder manipuliert)');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _dek.dispose();
    _disposed = true;
  }

  void _ensureUsable() {
    if (_disposed) {
      throw StateError('ContentCipher nach dispose() weiterverwendet');
    }
  }
}

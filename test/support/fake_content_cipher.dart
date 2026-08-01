import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:disponere/domain/services/content_cipher.dart';

/// Reversibler Test-Ersatz für [ContentCipher] — KEINE echte Krypto (die ist in
/// AP-1 am Gerät verifiziert). Zweck: die Verdrahtung des
/// `EncryptedJournalRepository` host-testbar machen (libsodium lädt am Host nicht).
///
/// „Verschlüsseln" = Base64 über `nonce ++ Klartext` (reversibel, Ergebnis ≠
/// Klartext); [decrypt] wirft [CryptoException] bei ungültigem Input — genug, um
/// Round-trip, „Chiffrat at-rest" und tolerantes Lesen zu prüfen.
///
/// **Warum eine Nonce, obwohl hier nichts verschlüsselt wird:** Der echte
/// [SodiumContentCipher] zieht pro `encrypt` eine frische Nonce, gleiche Eingabe
/// ergibt also verschiedene Blobs. Ein deterministisches Double würde ausgerechnet
/// diese Eigenschaft verbergen — Code, der (falsch) auf stabiles Chiffrat baut,
/// bliebe im Host-Test unentdeckt und fiele erst am Gerät auf. Das Double bildet
/// die Eigenschaft deshalb nach, ohne echte Krypto zu behaupten.
class FakeContentCipher implements ContentCipher {
  bool _disposed = false;
  final _rand = Random(0xD1590); // fest geseedet → Tests bleiben reproduzierbar
  int _counter = 0;

  @override
  String encrypt(String plaintext) {
    _ensureUsable();
    // 4-Byte-Pseudo-Nonce, damit gleiche Eingabe verschiedene Blobs ergibt. Der
    // Zähler garantiert Eindeutigkeit auch bei identischen Zufallswerten.
    final nonce = Uint8List.fromList([
      _rand.nextInt(256),
      _rand.nextInt(256),
      (_counter >> 8) & 0xFF,
      _counter & 0xFF,
    ]);
    _counter++;
    final body = utf8.encode(plaintext);
    return base64.encode(Uint8List.fromList([...nonce, ...body]));
  }

  @override
  String decrypt(String blob) {
    _ensureUsable();
    try {
      final bytes = base64.decode(blob);
      if (bytes.length < 4) throw const FormatException('zu kurz');
      return utf8.decode(bytes.sublist(4));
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

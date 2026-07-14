/// Fehler der Krypto-Schicht: falsche Passphrase/Recovery-Key, manipuliertes
/// Chiffrat oder kaputtes Format. Bewusst EIN Typ ohne Detail-Unterscheidung
/// nach außen (kein Orakel, ob „Schlüssel falsch" vs. „manipuliert").
class CryptoException implements Exception {
  const CryptoException(this.message);
  final String message;
  @override
  String toString() => 'CryptoException: $message';
}

/// Verschlüsselt/entschlüsselt einzelne Inhalts-Werte gegen den DEK. Eine Instanz
/// ist an einen entsperrten DEK gebunden (aus [KeyManager] nach dem Entsperren).
///
/// Die Pipeline und die Domain-Modelle wissen NICHTS hiervon — die Verschlüsselung
/// sitzt an der Repository-/Sync-Grenze (AP-2). Dieses Interface ist die Grenze.
abstract interface class ContentCipher {
  /// Verschlüsselt [plaintext] zu einem opaken Base64-Blob (`nonce ++ ciphertext`).
  /// Jeder Aufruf zieht eine **frische Nonce** — gleicher Klartext ergibt nie
  /// zweimal dasselbe Chiffrat (und nie eine Nonce-Wiederverwendung).
  String encrypt(String plaintext);

  /// Kehrt [encrypt] um. Wirft [CryptoException] bei falschem DEK, Manipulation
  /// (Poly1305-MAC schlägt fehl) oder kaputtem Blob.
  String decrypt(String blob);

  /// Nullt den DEK im geschützten Speicher (App sperren/Hintergrund). Danach
  /// werfen [encrypt]/[decrypt].
  void dispose();
}

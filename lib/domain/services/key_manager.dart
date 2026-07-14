import 'package:disponere/domain/models/crypto_vault.dart';
import 'package:disponere/domain/services/content_cipher.dart';

/// Verwaltet die Schlüssel-Hierarchie **Passphrase → KEK (Argon2id) → DEK →
/// Inhalt** (Implementierung Phase 2 §5). Der DEK ist der einzige Schlüssel, der
/// Inhalt entsperrt; er wird nie roh gespeichert, sondern doppelt gewrappt
/// (Passphrase + Recovery-Key). Passphrase-Wechsel wrappt nur den DEK neu — die
/// verschlüsselten Daten bleiben unberührt.
///
/// Abstrakt gehalten (Regel „Interfaces abstrakt"); Implementierung in
/// `lib/core/crypto/` gegen libsodium. Alle Methoden sind ohne Sync/Backend
/// testbar (AP-1, „Ring-1").
abstract interface class KeyManager {
  /// Erst-Setup: erzeugt einen frischen DEK, wrappt ihn mit der aus [passphrase]
  /// abgeleiteten KEK **und** mit einem neu erzeugten Recovery-Key. Liefert den
  /// [EncryptedVault] (nur Wrapper, kein Klartext-Schlüssel) und den Recovery-Key
  /// als Klartext — dem Nutzer **einmalig** anzuzeigen.
  Future<KeySetupResult> createVault(String passphrase);

  /// Entsperrt den DEK aus [vault] mit der [passphrase] und liefert einen
  /// [ContentCipher]. Wirft [CryptoException] bei falscher Passphrase.
  Future<ContentCipher> unlockWithPassphrase(
      EncryptedVault vault, String passphrase);

  /// Entsperrt denselben DEK über den [recoveryKey] (Passphrase vergessen /
  /// Neuinstallation). Wirft [CryptoException] bei falschem Recovery-Key.
  Future<ContentCipher> unlockWithRecoveryKey(
      EncryptedVault vault, String recoveryKey);

  /// Wechselt die Passphrase: entwrappt den DEK mit [oldPassphrase] und wrappt
  /// ihn (frisches Salt) mit [newPassphrase] neu. Die Daten werden **nicht** neu
  /// verschlüsselt; der Recovery-Wrapper bleibt gültig (gleicher DEK). Liefert
  /// den neuen [EncryptedVault]. Wirft [CryptoException] bei falscher [oldPassphrase].
  Future<EncryptedVault> changePassphrase(
    EncryptedVault vault, {
    required String oldPassphrase,
    required String newPassphrase,
  });
}

import 'dart:convert';

/// Argon2id-Parameter (Kosten-Faktoren). Werden mit dem Vault gespeichert, damit
/// ein späteres Härten der Parameter (stärkere Hardware) alte Geräte nicht
/// aussperrt: entsperrt wird immer mit den Parametern, unter denen gewrappt wurde.
/// Siehe [[design-mockup-and-data-model]] · Implementierung Phase 2 §5.3/§11.
class KdfParams {
  const KdfParams({required this.opsLimit, required this.memLimit});

  /// crypto_pwhash OPSLIMIT (Rechenkosten).
  final int opsLimit;

  /// crypto_pwhash MEMLIMIT in Bytes (Speicherkosten).
  final int memLimit;

  Map<String, dynamic> toJson() => {'opsLimit': opsLimit, 'memLimit': memLimit};

  factory KdfParams.fromJson(Map<String, dynamic> j) => KdfParams(
        opsLimit: (j['opsLimit'] as num).toInt(),
        memLimit: (j['memLimit'] as num).toInt(),
      );
}

/// Der verschlüsselte Schlüssel-Tresor eines Nutzers — enthält **ausschließlich
/// Wrapper**, nie den DEK im Klartext. Ohne Passphrase ODER Recovery-Key ist er
/// nutzlos. Genau diese Felder wandern in Phase 2 (AP-2/AP-5) in die gesyncte
/// `user_keys`-Tabelle; der Server sieht sie, kann damit aber nichts entsperren.
///
/// - [wrappedDekPassphrase]: DEK, gewrappt mit dem aus der Passphrase (+ [argon2Salt],
///   [kdfParams]) via Argon2id abgeleiteten KEK.
/// - [wrappedDekRecovery]: derselbe DEK, gewrappt mit dem Recovery-Key.
///
/// „Wrapped" = `base64(nonce ++ secretbox_ciphertext)`. Zwei Türen zum selben DEK.
class EncryptedVault {
  const EncryptedVault({
    required this.argon2Salt,
    required this.wrappedDekPassphrase,
    required this.wrappedDekRecovery,
    required this.kdfParams,
  });

  /// Argon2id-Salt (Base64). Nicht geheim — darf gesynct/serverseitig liegen.
  final String argon2Salt;

  /// DEK gewrappt mit dem Passphrase-KEK (Base64: nonce ++ ciphertext).
  final String wrappedDekPassphrase;

  /// DEK gewrappt mit dem Recovery-Key (Base64: nonce ++ ciphertext).
  final String wrappedDekRecovery;

  final KdfParams kdfParams;

  EncryptedVault copyWith({
    String? argon2Salt,
    String? wrappedDekPassphrase,
    String? wrappedDekRecovery,
    KdfParams? kdfParams,
  }) =>
      EncryptedVault(
        argon2Salt: argon2Salt ?? this.argon2Salt,
        wrappedDekPassphrase: wrappedDekPassphrase ?? this.wrappedDekPassphrase,
        wrappedDekRecovery: wrappedDekRecovery ?? this.wrappedDekRecovery,
        kdfParams: kdfParams ?? this.kdfParams,
      );

  Map<String, dynamic> toJson() => {
        'argon2Salt': argon2Salt,
        'wrappedDekPassphrase': wrappedDekPassphrase,
        'wrappedDekRecovery': wrappedDekRecovery,
        'kdfParams': kdfParams.toJson(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory EncryptedVault.fromJson(Map<String, dynamic> j) => EncryptedVault(
        argon2Salt: j['argon2Salt'] as String,
        wrappedDekPassphrase: j['wrappedDekPassphrase'] as String,
        wrappedDekRecovery: j['wrappedDekRecovery'] as String,
        kdfParams: KdfParams.fromJson(j['kdfParams'] as Map<String, dynamic>),
      );

  factory EncryptedVault.fromJsonString(String s) =>
      EncryptedVault.fromJson(jsonDecode(s) as Map<String, dynamic>);
}

/// Ergebnis des Erst-Setups: der [vault] (zum Speichern) und der [recoveryKey]
/// als Klartext-String — **einmalig** dem Nutzer anzuzeigen, danach nur bei ihm.
class KeySetupResult {
  const KeySetupResult({required this.vault, required this.recoveryKey});
  final EncryptedVault vault;

  /// Der Recovery-Key in menschenlesbaren Gruppen (Anzeige/Notiz). Wird nie
  /// gespeichert; entwrappt bei Passphrase-Verlust denselben DEK.
  final String recoveryKey;
}

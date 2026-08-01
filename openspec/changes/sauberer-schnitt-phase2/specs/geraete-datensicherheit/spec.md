## ADDED Requirements

### Requirement: Kein automatisches Backup der App-Daten

Die App MUST sich aus Androids Auto-Backup und Geräte-zu-Geräte-Transfer ausnehmen.
Weder die SQLCipher-Datenbank noch der Schlüsselspeicher
(`EncryptedSharedPreferences`) noch die durablen Klartext-Audiodateien unter
`pending_audio` dürfen das Gerät auf diesem Weg verlassen. Der Ausschluss MUST im
Manifest explizit deklariert sein und darf nicht vom Android-Default abhängen.

#### Scenario: Manifest deklariert den Ausschluss explizit

- **WHEN** `android/app/src/main/AndroidManifest.xml` gelesen wird
- **THEN** trägt das `<application>`-Element `android:allowBackup="false"`
- **AND** es verweist auf `dataExtractionRules` (Android 12+) und
  `fullBackupContent` (ältere Pfade), die Datenbank, Secure-Storage und
  `pending_audio` ausschließen

#### Scenario: Backup-Werkzeug findet keine App-Daten

- **WHEN** am Gerät `adb backup` bzw. eine Auto-Backup-Auslösung für das Paket
  `com.disponere.disponere` läuft
- **THEN** enthält das Ergebnis keine Datenbank-, Secure-Storage- oder
  Audio-Inhalte der App

#### Scenario: Der Ausschluss überlebt eine Änderung am Manifest

- **WHEN** die CI-Pipeline zu einem Commit läuft, der `allowBackup="false"`
  entfernt oder auf `true` setzt
- **THEN** schlägt die Pipeline mit einer Meldung fehl, die auf diese Anforderung
  verweist

### Requirement: Kein Nutzerinhalt in Systemlogs im Standard-Build

Roh-Transkripte, bereinigte Texte, Titel und Segmente sind Nutzerinhalt und dürfen
im Standard-Build nicht ins Android-Log geschrieben werden. Die ausführliche
Diagnose MUST ein bewusst zu setzendes Flag bleiben, und ein Build mit aktivem Flag
MUST in der App als solcher erkennbar sein.

#### Scenario: Standard-Build schweigt

- **WHEN** die App ohne `--dart-define=DISPONERE_VERBOSE=true` gebaut und eine
  Aufnahme verarbeitet wird
- **THEN** erscheint in `adb logcat` kein Transkript-, Titel- oder Segmenttext

#### Scenario: Dokumentierter Build-Befehl setzt das Flag nicht

- **WHEN** der in `CLAUDE.md` und den Geräte-Guides genannte Standard-Build-Befehl
  ausgeführt wird
- **THEN** enthält er `DISPONERE_BUILD_TIME`, aber nicht `DISPONERE_VERBOSE=true`

#### Scenario: Verbose-Build ist in der App erkennbar

- **WHEN** ein Build mit `DISPONERE_VERBOSE=true` gestartet wird
- **THEN** weist die Startseite neben dem Build-Zeitstempel sichtbar darauf hin,
  dass Diagnose-Logging aktiv ist

### Requirement: Einheitlich konfigurierter Schlüsselspeicher

Alle Zugriffe auf `flutter_secure_storage` MUST dieselbe, an genau einer Stelle
definierte Konfiguration verwenden, damit eine spätere Härtung nicht an einzelnen
Aufrufstellen vorbeigeht.

#### Scenario: Nur eine Definition der Speicher-Optionen

- **WHEN** `lib/` nach `AndroidOptions(` durchsucht wird
- **THEN** gibt es genau einen Treffer, und alle Nutzer (Datenbank-Schlüssel,
  User-Identität, Sprache, Theme, Onboarding) beziehen ihre Instanz daraus

### Requirement: Bekannte Klartext-Ausnahmen sind dokumentiert und befristet

Jede bewusste Abweichung von „Klartext gehört nicht auf die Platte und nicht auf
den Server" MUST an einer zentralen Stelle mit Bedrohungsmodell, getroffener
Entscheidung und einem Fälligkeits-Gate festgehalten sein. Eine Ausnahme ohne Gate
ist unzulässig.

#### Scenario: Register der Ausnahmen ist vollständig

- **WHEN** das Sicherheits-Register in der Doku gelesen wird
- **THEN** enthält es mindestens: die durable Klartext-WAV bis zur Transkription,
  die Kategorie-Namen im Klartext auf dem Server (§11), das Release-Signing mit
  Debug-Keystore und das Diagnose-Logging
- **AND** jeder Eintrag nennt Risiko, Entscheidung und ein Gate („vor AP-4" bzw.
  „vor Store-Release")

#### Scenario: Ein Gate blockiert den abhängigen Schritt

- **WHEN** eine Ausnahme mit dem Gate „vor AP-4" noch offen ist
- **THEN** ist AP-4 in `docs/STATUS.md` als blockiert ausgewiesen, mit Verweis auf
  den offenen Eintrag

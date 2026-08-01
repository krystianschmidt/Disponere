# geraete-datensicherheit

## Purpose

Schutz der Daten **auf dem Gerät** gegen Abflusswege, die nicht der Sync sind:
Betriebssystem-Backups und Geräte-Transfer, Systemlogs, der Schlüsselspeicher.

Disponere verarbeitet und speichert vollständig on-device; Daten verlassen das
Gerät ausschließlich als Chiffrat. Diese Fähigkeit sichert die Kehrseite davon —
denn At-rest-Verschlüsselung ist wertlos, wenn eine Plattformfunktion Chiffrat und
Schlüssel gemeinsam abtransportiert.

Abgrenzung: Was der **Server** sieht, gehört zu `kategorie-vertraulichkeit` und
zur Feldliste in `docs/phase2/AP3-Backend-Plan.md § 1`.

## Requirements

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
ist unzulässig. Geschlossene Einträge MUST als geschlossen sichtbar bleiben, statt
zu verschwinden — sonst geht die Begründung verloren, warum etwas heute so ist.

#### Scenario: Register der Ausnahmen ist vollständig

- **WHEN** das Sicherheits-Register in der Doku gelesen wird
- **THEN** enthält es jede bewusste Klartext-Abweichung als eigenen Eintrag,
  darunter die durable Klartext-WAV bis zur Transkription, das Release-Signing mit
  Debug-Keystore, das Diagnose-Logging und die sichtbaren Struktur-Metadaten der
  Kategorien
- **AND** jeder offene Eintrag nennt Risiko, Entscheidung und ein Gate („vor AP-4"
  bzw. „vor Store-Release")
- **AND** jeder geschlossene Eintrag nennt den Build, in dem er geschlossen wurde

#### Scenario: Ein Gate blockiert den abhängigen Schritt

- **WHEN** ein Register-Eintrag mit einem Gate noch offen ist
- **THEN** ist der davon abhängige Arbeitsschritt in `docs/STATUS.md` als blockiert
  ausgewiesen, mit Verweis auf den offenen Eintrag

### Requirement: Temporäre Markdown-Exporte werden vollständig bereinigt

Die App MUST Klartext-Markdown für das System-Share-Sheet ausschließlich in
einem app-eigenen temporären Exportverzeichnis und unter einem kollisionsfreien
internen Namen erzeugen. Sie MUST die app-eigene Datei nach Erfolg, Abbruch oder
Fehler des Share-Aufrufs löschen und MUST Reste eines Prozessabbruchs beim
nächsten Bootstrap best-effort bereinigen.

#### Scenario: Share-Sheet wird abgeschlossen

- **WHEN** das Share-Sheet nach einer Markdown-Freigabe zurückkehrt
- **THEN** existiert die von der App erzeugte temporäre Markdown-Datei nicht mehr
- **AND** darf nur die bewusst gewählte Ziel-App eine eigene Klartextkopie behalten

#### Scenario: Share-Sheet wird abgebrochen oder wirft einen Fehler

- **WHEN** der Share-Aufruf ohne erfolgreiche Übergabe zurückkehrt oder eine Exception auslöst
- **THEN** löscht die App ihre temporäre Markdown-Datei im `finally`-Pfad
- **AND** reicht einen fachlich sichtbaren Fehler weiterhin an den aufrufenden Screen zurück

#### Scenario: Prozess endet vor der Bereinigung

- **WHEN** nach einem Prozessabbruch eine Exportdatei im app-eigenen Tempverzeichnis verbleibt
- **THEN** entfernt der nächste Bootstrap diese Datei best-effort vor Nutzerinteraktion
- **AND** fasst der Cleanup keine Dateien außerhalb des dedizierten Exportverzeichnisses an

#### Scenario: Zwei Exporte besitzen denselben Anzeigenamen

- **WHEN** zwei Exporte denselben gewünschten Dateinamen verwenden
- **THEN** erhalten sie unterschiedliche interne Pfade
- **AND** kann kein Anzeigename einen Pfad außerhalb des Exportverzeichnisses auswählen

### Requirement: Jede unverschlüsselte WAV besitzt genau einen Lifecycle-Verantwortlichen

Von der Dateianlage bis zum verschlüsselten Rohtranskript MUST zu jedem Zeitpunkt
genau eine Komponente die unverschlüsselte WAV besitzen. Eine Besitzübergabe MUST
explizit erfolgen; jeder Abbau ohne Übergabe MUST Streams und Handles schließen
und die noch eigene WAV über einen idempotenten Cleanup löschen.

#### Scenario: Aufnahme wird explizit abgebrochen

- **WHEN** Nutzer System-Zurück, Abbrechen oder einen Sprachwechsel bestätigen
- **THEN** wartet die App den gemeinsamen Recording-Teardown ab
- **AND** bleiben weder offener Recorder/Stream noch eine unübergebene WAV zurück

#### Scenario: Recording-Screen wird ungeplant abgebaut

- **WHEN** der Recording-Screen ohne abgeschlossene Besitzübergabe disposed wird
- **THEN** entkoppelt der Fallback weitere Schreibzugriffe und schließt das Dateihandle
- **AND** löscht er die noch vom Screen besessene WAV

#### Scenario: Fertige WAV wird an die Verarbeitung übergeben

- **WHEN** der Recording-Screen eine finalisierte WAV an den Processing-Screen übergibt
- **THEN** löscht der anschließende Abbau des Recording-Screens diese Datei nicht
- **AND** übernimmt der Active Job den Besitz erst nach erfolgreichem Recovery-Anker

#### Scenario: Anchor-Retry wird verlassen

- **WHEN** ein Anchor-Write scheitert und Nutzer den sichtbaren Retry-Zustand verlassen
- **THEN** löscht der Processing-Screen die noch nicht an einen Active Job übergebene WAV
- **AND** verbleibt kein Job ohne persistenten Recovery-Anker

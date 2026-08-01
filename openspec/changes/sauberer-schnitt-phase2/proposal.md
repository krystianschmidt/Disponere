## Why

Phase 2 hat den geräte-unabhängigen Teil fertiggestellt, aber in acht schnellen
Geräte-Feedback-Runden (`.80`–`.88`). Die Latte ist grün (400 Host-Tests, `flutter
analyze` sauber, keine verwaisten Dateien, keine hartkodierten Secrets) — darunter
haben sich jedoch **eine echte Sicherheitslücke**, Code-Leichen, Doku-Drift und
eine unbesetzte OpenSpec-Baseline angesammelt. Der nächste Schritt (AP-4: Sync +
E2EE live + Bestands-Migration) ist der riskanteste des Projekts und macht jede
dieser Altlasten teurer. Dieser Change zieht davor einen sauberen Schnitt.

**Der Auslöser mit Frist:** `android:allowBackup` ist nicht gesetzt und steht damit
auf `true`. Androids Auto-Backup sichert App-Daten in die Google-Cloud — die
SQLCipher-Datenbank, die `EncryptedSharedPreferences` **mit dem DB-Schlüssel** und
die durablen Klartext-WAVs unter `pending_audio`. Das durchbricht die harte Regel
„Daten verlassen das Gerät ausschließlich als Chiffrat" **heute schon, ohne jeden
Sync**, und untergräbt die gesamte AP-1/AP-2-Krypto-Arbeit: der Schlüssel reist mit.

## What Changes

**A — Sicherheit (der eigentliche Anlass)**

- `android:allowBackup="false"` + explizite `dataExtractionRules`/`fullBackupContent`
  setzen, damit weder Cloud-Backup noch Geräte-Transfer die verschlüsselte DB,
  den Schlüsselspeicher oder `pending_audio` mitnehmen.
- **Verbose-Logging vom Default entkoppeln:** `vlog` schreibt Roh-Transkripte und
  Titel im Klartext ins logcat. Das Flag bleibt für die Geräte-Diagnose, aber der
  dokumentierte Standard-Build-Befehl setzt es nicht mehr; der Build-Badge zeigt
  sichtbar an, wenn ein Build verbose ist.
- **Offene Sicherheits-Entscheidungen schriftlich fixieren statt implizit lassen:**
  Release-Signing (aktuell Debug-Keystore), Kategorie-Namen im Klartext auf dem
  Server (§11), Klartext-WAV bis zur STT. Jede bekommt Bedrohungsmodell,
  Entscheidung und **Fälligkeits-Gate** (vor AP-4 / vor Store).

**B — Code-Hygiene**

- [diagnostics.dart](../../../lib/core/diagnostics.dart) entschlacken: 103 Zeilen
  Datei, **43 KB** — davon 34 `// Vorher:`-Zeilen Build-Tag-Historie (einzelne bis
  2.200 Zeichen). Die Historie dupliziert `Verlauf_Phase2.md`; der echte Code sind
  ~20 Zeilen. Historie raus (bleibt im git), nur der aktuelle `kBuildTag` bleibt.
- Veralteten Doku-Kommentar an `kAutoTasks` korrigieren („Deutsch nutzt die
  instant-Regex" — die Regex ist seit `.79` entfernt, alle Sprachen nutzen den
  Hybrid).
- `FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))`
  ist an 6 Stellen kopiert → eine gemeinsame Konstante, damit eine künftige
  Härtung nicht 6× nachgezogen werden muss.
- **TODO-Inventar:** 36 offene TODOs, davon 16 mit `TODO(phase2)` — wir *sind* in
  Phase 2, also sind sie entweder fällig oder falsch etikettiert. Jedes einmal
  bewerten: erledigen, korrekt umetikettieren oder streichen.

**C — Doku-Konsistenz**

- Drift korrigieren: `docs/README.md` nennt Verlauf_Phase2 als `.35`–`.78` (ist
  `.88`); `Uebergabe_Phase2.md` listet die vom E2EE-Decorator verschlüsselten
  Felder unvollständig (Code verschlüsselt zusätzlich `title` und
  `tasks.sourceText`); `STATUS.md` nennt als offenen Geräte-Test `.76`–`.80` bei
  Stand `.88`; CLAUDE.md kennt `App-Durchlaeufe.md`/`Test-Suite.md`/
  `Tooling-Setup.md` nicht, `docs/README.md` schon.
- **Regel gegen künftigen Drift:** je Aussage genau eine Quelle. Die bestehende
  „Doku aktuell halten"-Tabelle in CLAUDE.md wird um die Fälle erweitert, die
  gerade gedriftet sind (Feldlisten, Build-Spannen, Datei-Inventar).

**D — Arbeitskonzept & OpenSpec-Anbindung**

- `.claude/` und `openspec/` sind **untracked** — das Arbeitskonzept liegt nicht
  im Repo. Beides versionieren (mit `settings.local.json` weiterhin ignoriert).
- `openspec/specs/` ist **leer**: künftige Changes haben keine Baseline, gegen die
  sie Deltas sind. Statt die ganze App rückwirkend zu spezifizieren (unbezahlbar,
  siehe Non-Goals) wird die Baseline mit **diesem** Change eröffnet und wächst
  danach pro Change über `/opsx:sync`.
- `openspec/config.yaml` ist unausgefüllt (nur Beispiel-Kommentare) → Projekt-
  Kontext und Artefakt-Regeln eintragen, damit generierte Artefakte auf Deutsch
  und mit den harten Architektur-Regeln entstehen.
- **Abgrenzung dokumentieren:** wann `docs/` (Warum, Historie, Betriebswissen),
  wann OpenSpec (Verhaltens-Kontrakt, geplante Änderung). Ohne diese Regel entsteht
  eine dritte Doku-Ebene neben CLAUDE.md und `docs/`.

**E — Verifikations-Gate**

- Festschreiben, was „grün" heißt (analyze sauber · Host-Tests grün · Build-Tag
  hochgezählt · TODO-Liste gesichtet) und dass CI dieses Gate durchsetzt.
- CI um einen Check erweitern, der die neu gesetzten Sicherheits-Merkmale (z. B.
  `allowBackup="false"`) nicht still zurückfallen lässt.

**Non-Goals** (bewusst draußen, damit der Schnitt endlich ist):

- Keine rückwirkende Voll-Spezifikation der bestehenden App.
- Keine Implementierung von AP-4, der Kategorie-Verschlüsselung oder der
  Klartext→Chiffrat-Migration — nur die Entscheidungen dazu werden fixiert.
- Keine Umstrukturierung der großen UI-Dateien (`journal_screen.dart` 1.454 Z.,
  `detail_edit_widgets.dart` 1.233 Z.). Sie sind groß, aber getestet und stabil;
  ein Refactor kurz vor AP-4 ist Risiko ohne Gegenwert. Als Kandidat notiert.
- Keine Verhaltensänderung der Pipeline. Deutsch muss byte-identisch bleiben.

## Capabilities

### New Capabilities

- `geraete-datensicherheit`: Schutz der Daten auf dem Gerät gegen Abfluss auf
  Wegen, die nicht der Sync sind — Backup-/Transfer-Ausschluss, kein Nutzerinhalt
  in Systemlogs, Schlüsselspeicher-Härtung, die dokumentierten Klartext-Ausnahmen
  und ihre Fälligkeit.
- `projekt-arbeitskonzept`: Der im Repo verbindliche Arbeits-Kontrakt — welche
  Doku welche Aussage besitzt, wann OpenSpec statt `docs/` benutzt wird, wie die
  Spec-Baseline wächst, und was „grün" vor einem Commit heißt.

### Modified Capabilities

Keine — `openspec/specs/` ist leer, dieser Change eröffnet die Baseline.

## Impact

**Code:** `android/app/src/main/AndroidManifest.xml` (+ neue
`res/xml`-Backup-Regeln), `lib/core/diagnostics.dart`, ein neuer gemeinsamer
Secure-Storage-Konstruktor (berührt `core/db`, `core/identity`, `core/lang`,
`core/theme`, `features/onboarding`), verstreute TODO-Kommentare.

**Doku:** `CLAUDE.md`, `docs/README.md`, `docs/STATUS.md`,
`docs/phase2/Uebergabe_Phase2.md`, `docs/phase2/AP3-Backend-Plan.md` (§11-Gate).

**Repo/Prozess:** `.gitignore`, `.github/workflows/ci.yml`, `openspec/config.yaml`,
neu versionierte `.claude/` und `openspec/`.

**Risiko:** gering und bewusst so geschnitten. Der einzige funktional wirksame
Eingriff ist `allowBackup="false"` — er ändert nichts an der App, verhindert aber,
dass ein bestehendes Cloud-Backup zurückgespielt wird; das ist die beabsichtigte
Wirkung und muss am Gerät verifiziert werden. Alles Übrige ist verhaltensneutral
und durch die bestehende Test-Latte abgesichert.

**Abhängigkeit:** Dieser Change sollte **vor AP-4** landen. Danach kostet jede
dieser Korrekturen zusätzlich eine Daten- oder Server-Migration.

## Context

Der Audit vom 2026-07-28 (Stand `.88`) hat den Ist-Zustand gemessen, nicht geschätzt:

| Geprüft | Befund |
|---|---|
| `flutter analyze` | sauber |
| Host-Test-Suite | 400 grün, 4 host-übersprungen (Crypto) |
| Verwaiste Dart-Dateien | keine (nur `main.dart`, erwartungsgemäß) |
| Hartkodierte Geheimnisse | keine in `lib/`, `android/`, `self-host/` |
| `self-host/.gitignore` | schützt `.env` korrekt |
| Lint-Regeln | über `flutter_lints` hinaus verschärft (seit `.78`) |
| CI | läuft (analyze + test bei Push/PR) |
| **`android:allowBackup`** | **nicht gesetzt → Android-Default `true`** |
| `diagnostics.dart` | 103 Zeilen / **43 KB**, 34 `// Vorher:`-Historie-Zeilen |
| `AndroidOptions(...)` | 6× kopiert |
| Offene TODOs | 36 (16× `phase2`, 14× `phase3`, 3× `ap4`, 1× `ap5`) |
| `openspec/specs/` | leer |
| `.claude/`, `openspec/` | unversioniert |

Die Substanz ist also gut. Der Schnitt betrifft die Ränder — mit einer Ausnahme,
die keine Kosmetik ist.

**Warum `allowBackup` schwer wiegt.** Die Architektur schützt Daten *at rest* über
SQLCipher, und der DB-Schlüssel liegt in `flutter_secure_storage` (auf Android:
`EncryptedSharedPreferences`). Androids Auto-Backup sichert standardmäßig sowohl
`shared_prefs` als auch die App-Verzeichnisse. Damit wandern **Chiffrat und
Schlüssel gemeinsam** in ein Google-Konto — plus die durablen Klartext-WAVs unter
`pending_audio`, die bewusst bis zur Transkription unverschlüsselt liegen. Das ist
kein theoretischer Sync-Vorgriff; es passiert im heutigen Build. Jede Zeile
AP-1/AP-2-Krypto adressiert einen Angreifer, der die Datei sieht — dieser Pfad
gibt ihm den Schlüssel dazu.

**Warum jetzt.** AP-4 schaltet Sync und E2EE live und migriert Bestandsdaten. Nach
diesem Schritt kostet jede der hier gelisteten Korrekturen zusätzlich eine Daten-
oder Server-Migration. Der Schnitt ist billig, solange die Datenbank noch
ausschließlich lokal ist.

## Goals / Non-Goals

**Goals:**

- Den Backup-Abflusspfad schließen und gegen stilles Zurückfallen absichern.
- Die vier Klartext-Ausnahmen aus dem Kopf ins Repo holen — mit Bedrohungsmodell
  und Fälligkeits-Gate, sodass „vor AP-4" und „vor Store" prüfbar wird.
- Den Quelltext von Ballast befreien, der dort nur historisch gewachsen ist.
- Doku-Drift beseitigen **und** die Regel etablieren, die ihn erzeugt hat.
- OpenSpec so verankern, dass es die vorhandene Doku ergänzt statt verdoppelt.

**Non-Goals:**

- Keine Implementierung von AP-4, Kategorie-Verschlüsselung oder der
  Klartext→Chiffrat-Migration.
- Keine rückwirkende Voll-Spezifikation der App.
- Kein Refactor der großen UI-Dateien.
- Keine Verhaltensänderung der Pipeline — Deutsch bleibt byte-identisch.
- Kein `dart format`-Gate (bewusste Projekt-Entscheidung, s. `ci.yml`).

## Decisions

### D1 — Vollständiger Backup-Ausschluss statt selektiver Regeln

`android:allowBackup="false"` plus explizite `dataExtractionRules` und
`fullBackupContent`, die zusätzlich Datenbank, `shared_prefs` und `pending_audio`
ausschließen.

*Alternative:* nur selektive Ausschluss-Regeln bei `allowBackup="true"`. Verworfen —
die Regeln greifen je nach API-Level unterschiedlich, und eine neue Datei an einem
neuen Ort fiele stillschweigend durch. Bei einer App, deren Kernversprechen
„verlässt das Gerät nur als Chiffrat" lautet, ist der Default-Ausschluss die
richtige Grundhaltung; die Regel-Dateien sind der Gürtel zum Hosenträger.

*Konsequenz, die benannt werden muss:* Ohne Backup und ohne Sync bedeutet
Deinstallation oder Geräteverlust **vollständigen Datenverlust**. Das ist bereits
heute faktisch so (ein wiederhergestellter Schlüssel ohne passende DB nützt
nichts), wird aber jetzt explizit. Die Antwort darauf ist AP-4/AP-5, nicht das
Cloud-Backup. Bis dahin ist der Markdown-Export der einzige Ausweg — das gehört in
die Doku und, sobald AP-5 ansteht, in die Onboarding-UX.

### D2 — Diagnose-Logging: Flag behalten, Default und Sichtbarkeit ändern

`vlog`/`kVerboseLog` bleiben — sie haben die Foreground-Service-Diagnose
(`.67`–`.72`) überhaupt erst möglich gemacht. Geändert wird: der dokumentierte
Standard-Build-Befehl setzt das Flag nicht mehr, und ein Verbose-Build weist im
Build-Badge sichtbar darauf hin.

*Alternative:* `vlog` entfernen. Verworfen — die Geräte-Diagnose ist bei einer
On-Device-Pipeline ohne Server-Telemetrie das einzige Werkzeug. Das Problem war nie
das Flag, sondern dass es im Standard-Befehl stand und man einem APK nicht ansieht,
ob es verbose ist.

### D3 — Build-Tag-Historie löschen, nicht umziehen

Die 34 `// Vorher:`-Zeilen fliegen ersatzlos aus `diagnostics.dart`. Voraussetzung
ist eine **vorherige Abdeckungsprüfung**: jeder Tag muss inhaltlich in
`Verlauf_Phase2.md` (bzw. `Verlauf_Phase1.md`) wiederzufinden sein. Was fehlt, wird
vorher dorthin übernommen.

*Alternative:* die Historie geschlossen nach `Verlauf_Phase2.md` kopieren.
Verworfen — sie ist dort größtenteils bereits in besserer Form vorhanden; ein
zweiter, roher Abzug erzeugt genau die Doppelquelle, die dieser Change abschaffen
soll. Git hält den Rest ohnehin vor.

### D4 — Sicherheits-Register als eigene Datei

Neue Datei `docs/konzept/Sicherheits-Register.md` als alleinige Besitzerin der
Ausnahmen. Je Eintrag: was im Klartext liegt, wer es sehen könnte, warum es so ist,
und ab wann es nicht mehr sein darf. `CLAUDE.md` und `STATUS.md` verweisen darauf,
statt die Warnungen zu wiederholen (`STATUS.md` trägt heute eine
Verbose-Warnung, die dort nicht hingehört).

*Alternative:* ein Abschnitt in `Konzept_KI-Sprachtagebuch_Plan.md`. Verworfen —
das Register hat einen anderen Lebenszyklus als das Konzept: es wird abgearbeitet,
nicht fortgeschrieben, und es muss vor Gates konsultierbar sein.

### D5 — Spec-Baseline wächst mit, kein Retro-Spec

`openspec/specs/` beginnt mit den zwei Capabilities dieses Changes und wächst
danach pro Change über `/opsx:sync`.

*Alternative:* die bestehende App rückwirkend spezifizieren (Pipeline, Edit-Modus,
Aufgaben, Klassifikation, Recovery …). Verworfen — der Aufwand ginge in die Wochen,
und das Ergebnis wäre eine aus dem Code abgeschriebene Spec, die nichts absichert.
Der Pipeline-Kontrakt in `docs/konzept/` leistet für den Kern bereits, was eine
Spec leisten würde; ihn zu duplizieren wäre ein Rückschritt.

*Abgrenzung, die daraus folgt:* `docs/` besitzt Warum, Historie und
Betriebswissen. OpenSpec besitzt den Verhaltens-Kontrakt einer **geplanten**
Änderung. Der Pipeline-Kontrakt bleibt, wo er ist — er beschreibt eine bestehende,
abgenommene Fähigkeit.

### D6 — CI prüft die Sicherheits-Merkmale textuell

Ein zusätzlicher CI-Schritt prüft, dass `allowBackup="false"` im Manifest steht.
Bewusst simpel (Textprüfung), weil ein echter Instrumentierungstest ein Gerät oder
einen Emulator bräuchte, was die Pipeline heute nicht hat.

*Alternative:* Emulator-Job mit Backup-Prüfung. Verworfen für diesen Change —
Aufwand und Laufzeit stehen in keinem Verhältnis; die einmalige Geräte-Verifikation
deckt die Wirkung ab, der CI-Schritt nur die Regression.

### D7 — TODOs werden gesichtet, nicht abgearbeitet

Die 16 `TODO(phase2)` werden einzeln bewertet und entweder als Kleinigkeit erledigt,
korrekt umetikettiert oder gestrichen. Was echte Arbeit ist, wird zu einem eigenen
Change und **nicht** in diesem Schnitt mitgenommen.

*Alternative:* alle offenen `phase2`-TODOs erledigen. Verworfen — darunter sind
Brocken (Classifier ins Isolate, Unterkategorie-Automatik), die den Schnitt in ein
unbegrenztes Projekt verwandeln würden.

### D8 — Eine Secure-Storage-Konstante in `lib/core/`

Die sechsfach kopierte Konfiguration wird zu einer Konstante neben den übrigen
Kern-Bausteinen. Rein mechanisch, durch die bestehende Test-Latte abgedeckt.

## Risks / Trade-offs

- **Nutzer verliert Daten bei Deinstallation** → Das ist die Kehrseite von D1 und
  faktisch schon heute wahr. Mitigation: im Sicherheits-Register und in der
  Nutzer-Doku benennen; Markdown-Export als Zwischenlösung ausweisen; AP-5
  (Recovery/Onboarding) muss die dauerhafte Antwort liefern.
- **`allowBackup="false"` wirkt erst nach Neuinstallation** → Ein Gerät mit
  bestehendem Backup behält es zunächst. Mitigation: bei der Geräte-Verifikation
  bewusst neu installieren, nicht nur überinstallieren; im Register vermerken.
- **Löschen der Build-Tag-Historie verliert Kontext** → Mitigation: die
  Abdeckungsprüfung aus D3 ist Voraussetzung, nicht Nachgedanke. Im Zweifel bleibt
  der Tag drin.
- **Doku-Umbau erzeugt neuen Drift** → Mitigation: der Change endet erst, wenn die
  Besitz-Regel in `CLAUDE.md` steht; die Korrekturen ohne die Regel wären in drei
  Runden wieder verloren.
- **Scope-Creep über die TODO-Sichtung** → Mitigation: D7 ist bindend; jedes TODO,
  das mehr als eine triviale Änderung bedeutet, wird notiert und verlassen.
- **OpenSpec wird zur dritten Doku-Ebene** → Mitigation: D5 grenzt ab; ohne den
  schriftlichen Abschnitt in `CLAUDE.md` gilt dieser Change als unfertig.

## Migration Plan

Reihenfolge ist relevant — Sicherheit zuerst, damit ein Abbruch mittendrin den
wichtigsten Teil trotzdem geliefert hat:

1. **A (Sicherheit)** — Manifest, Backup-Regeln, CI-Prüfung, Build-Badge,
   Sicherheits-Register. Danach Geräte-Verifikation mit **Neuinstallation**.
2. **B (Code-Hygiene)** — Abdeckungsprüfung, dann `diagnostics.dart`,
   Secure-Storage-Konstante, veralteter `kAutoTasks`-Kommentar, TODO-Sichtung.
3. **C (Doku)** — Drift-Korrekturen, dann die Besitz-Regel in `CLAUDE.md`.
4. **D (Arbeitskonzept)** — `.gitignore`, `openspec/config.yaml`, Abgrenzung,
   `.claude/` und `openspec/` versionieren.
5. **Abschluss** — `kBuildTag` hochzählen, Verifikations-Gate durchlaufen,
   `STATUS.md` fortschreiben, Delta-Specs in die Baseline syncen.

**Rollback:** Alle Schritte außer D1 sind verhaltensneutral und über git
rücknehmbar. D1 ist ebenfalls rücknehmbar, aber ein in der Zwischenzeit
weggefallenes Cloud-Backup kommt nicht zurück — was hier die beabsichtigte Wirkung
und kein Schaden ist.

**Verifikation:** `flutter analyze` sauber · 400 Host-Tests weiter grün ·
Geräte-Lauf mit Neuinstallation (Aufnahme end-to-end, `adb logcat` ohne
Nutzerinhalt, Backup-Versuch ohne App-Daten) · Deutsch byte-identisch.

## Open Questions

1. **§11 — Kategorie-Namen verschlüsseln?** Selbst benannte Kategorien („Therapie",
   „Scheidung") sind aussagekräftiger als mancher Notiz-Inhalt und gingen heute im
   Klartext auf den Server. Die Begründung dagegen ist rein technisch (Kollision
   mit dem `seedDefaultCategories`-SQL). Dieser Change **entscheidet das nicht**,
   trägt es aber mit Gate „vor AP-4" ins Register. → eigener Change.
2. **`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` behalten?** Play beschränkt die
   Permission; sie kam gegen Samsungs FGS-Killing rein (`.72`). Vor einem
   Store-Release zu bewerten — hier nur als Register-Eintrag mit Gate „vor Store".
3. **Wie fein wird die Baseline?** Die Granularität der Capabilities zeigt sich
   erst am zweiten und dritten Change. Bewusst offen gelassen statt jetzt
   überstrukturiert.

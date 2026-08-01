# projekt-arbeitskonzept

## Purpose

Der im Repo verbindliche Arbeits-Kontrakt: welche Dokumentation welche Aussage
besitzt, wann OpenSpec statt `docs/` benutzt wird, wie die Spec-Baseline wächst,
und was „grün" vor einem Commit heißt.

Diese Fähigkeit beschreibt nicht das Produkt, sondern **wie an ihm gearbeitet
wird**. Sie existiert, weil derselbe Sachverhalt an zwei Stellen zu führen der
zuverlässigste Weg ist, beide auseinanderlaufen zu lassen — und weil eine
Test-Latte nur trägt, wenn alle dasselbe darunter verstehen.

## Requirements

### Requirement: Das Arbeitskonzept liegt versioniert im Repo

Die Regeln, nach denen an diesem Projekt gearbeitet wird — Claude-Konfiguration,
Skills, OpenSpec-Planungsartefakte — MUST im Repository versioniert sein.
Maschinen- oder personenspezifische Dateien und alles, was Geheimnisse enthalten
kann, MUST davon ausgenommen bleiben.

#### Scenario: Konfiguration ist eingecheckt

- **WHEN** `git status` in einem sauberen Arbeitsverzeichnis läuft
- **THEN** erscheinen weder `.claude/` noch `openspec/` als unversioniert

#### Scenario: Lokales und Geheimes bleibt draußen

- **WHEN** die Ignorier-Regeln geprüft werden
- **THEN** sind `.claude/settings.local.json` und `.claude/scheduled_tasks.lock`
  ausgeschlossen, `.claude/commands/`, `.claude/skills/` und `openspec/` dagegen
  versioniert

### Requirement: Jede Aussage hat genau eine besitzende Datei

Eine Tatsache über das Projekt — eine Feldliste, eine Build-Spanne, ein
Datei-Inventar, ein Messwert — MUST genau eine besitzende Datei haben. Andere
Dokumente verweisen darauf, statt sie zu wiederholen. Wiederholung SHALL nur dort
zulässig sein, wo sie ausdrücklich als Zusammenfassung gekennzeichnet ist.

#### Scenario: Doppelt geführte Angaben sind aufgelöst

- **WHEN** die Doku nach den bekannten Drift-Stellen geprüft wird
- **THEN** stehen die vom E2EE-Decorator verschlüsselten Felder nur noch an einer
  Stelle, und `docs/STATUS.md` sowie `docs/README.md` verweisen darauf
- **AND** die Build-Tag-Historie steht ausschließlich in
  `docs/phase2/Verlauf_Phase2.md`, nicht zusätzlich im Quelltext

#### Scenario: Das Datei-Inventar stimmt überein

- **WHEN** die Doku-Liste in `CLAUDE.md` mit `docs/README.md` verglichen wird
- **THEN** nennen beide dieselben Dateien, und jede genannte Datei existiert

#### Scenario: Ein Auslöser benennt die nachzuziehende Datei

- **WHEN** die Tabelle „Doku aktuell halten" in `CLAUDE.md` gelesen wird
- **THEN** enthält sie für jede der aufgelösten Drift-Klassen (Feldlisten,
  Build-Spannen, Datei-Inventar) einen Auslöser mit genau einer Zieldatei

### Requirement: Abgrenzung zwischen Projekt-Doku und OpenSpec

Das Repo MUST festschreiben, wann `docs/` und wann OpenSpec benutzt wird, damit
keine dritte, konkurrierende Doku-Ebene entsteht. `docs/` besitzt das Warum, die
Historie und das Betriebswissen; OpenSpec besitzt den Verhaltens-Kontrakt und
geplante Änderungen.

#### Scenario: Die Regel ist auffindbar

- **WHEN** ein neuer Mitarbeiter oder eine frische Session `CLAUDE.md` liest
- **THEN** findet sie einen Abschnitt, der beide Ebenen gegeneinander abgrenzt und
  je ein Beispiel nennt

#### Scenario: Eine geplante Änderung landet in OpenSpec

- **WHEN** eine Änderung am Verhalten der App geplant wird
- **THEN** entsteht ein OpenSpec-Change mit Proposal, Specs, Design und Tasks
- **AND** `docs/` wird erst beim Abschluss fortgeschrieben, nicht parallel geführt

### Requirement: Die Spec-Baseline wächst inkrementell

`openspec/specs/` MUST als lebende Baseline geführt werden, gegen die künftige
Changes Deltas sind. Die bestehende App SHALL nicht rückwirkend vollständig
spezifiziert werden; die Baseline wächst um genau die Fähigkeiten, die ein Change
berührt.

#### Scenario: Ein abgeschlossener Change speist die Baseline

- **WHEN** ein Change implementiert und abgenommen ist
- **THEN** werden seine Delta-Specs über den Sync-Schritt in `openspec/specs/`
  überführt, bevor der Change archiviert wird

#### Scenario: Widersprechende Deltas werden beim Sync zusammengeführt

- **WHEN** ein späterer Change eine Aussage eines früheren Deltas überholt (etwa
  weil er ein offenes Gate schließt) und beide in dieselbe Baseline wandern
- **THEN** trägt die Baseline den **aktuellen** Stand, nicht beide Fassungen
  nebeneinander
- **AND** die Zusammenführung wird beim Sync benannt, statt still zu geschehen

#### Scenario: Projekt-Kontext steuert generierte Artefakte

- **WHEN** `openspec/config.yaml` gelesen wird
- **THEN** enthält es den Projekt-Kontext (Tech-Stack, harte Architektur-Regeln,
  Sprache der Artefakte) statt der ausgelieferten Beispiel-Kommentare

### Requirement: Ein definiertes Verifikations-Gate vor jedem Commit

Das Repo MUST festschreiben, was „grün" bedeutet, und die CI MUST dasselbe Gate
durchsetzen wie die lokale Arbeit — damit „es läuft bei mir" nie die Grundlage
einer Abnahme ist.

#### Scenario: Das Gate ist benannt

- **WHEN** die Verifikations-Regel im Repo gelesen wird
- **THEN** nennt sie: `flutter analyze` ohne Befund, die Host-Test-Suite grün,
  `kBuildTag` bei relevanten Änderungen hochgezählt und die TODO-Liste gesichtet

#### Scenario: CI setzt dasselbe Gate durch

- **WHEN** ein Pull Request oder ein Push auf `main` läuft
- **THEN** prüft die Pipeline Analyzer, Test-Suite und die Sicherheits-Merkmale
  aus `geraete-datensicherheit`

#### Scenario: Ein wackliger Test gilt nicht als grün

- **WHEN** der Verdacht besteht, dass ein Test nur manchmal fehlschlägt
- **THEN** wird die Suite mehrfach hintereinander ausgeführt, statt aus einem
  einzelnen Lauf auf „grün" oder „rot" zu schließen

### Requirement: TODO-Etiketten sagen die Wahrheit

Ein `TODO(phaseN)` MUST die Phase benennen, in der die Arbeit tatsächlich fällig
ist. Ein TODO, dessen Phase bereits läuft, MUST entweder erledigt oder
umetikettiert werden; es darf nicht stillschweigend stehen bleiben.

#### Scenario: Kein TODO ist überfällig etikettiert

- **WHEN** `lib/` nach `TODO(` durchsucht wird, während Phase 2 läuft
- **THEN** trägt kein verbliebenes TODO die Marke `phase2`, ohne dass es im
  aktuellen Change als Aufgabe geführt wird

#### Scenario: Das Inventar ist nachvollziehbar

- **WHEN** die TODO-Sichtung abgeschlossen ist
- **THEN** ist für jedes ursprünglich vorhandene `TODO(phase2)` festgehalten, ob
  es erledigt, umetikettiert oder gestrichen wurde

#### Scenario: Ein Fehler wird nicht als aufgeschobene Arbeit etikettiert

- **WHEN** sich bei der Sichtung herausstellt, dass ein TODO einen erreichbaren
  Fehler beschreibt statt geplanter Arbeit
- **THEN** wird es als Fehler kenntlich gemacht, mit Reproduktion
- **AND** es wird nicht stillschweigend in eine spätere Phase verschoben

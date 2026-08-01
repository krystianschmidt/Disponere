# AGENTS.md — Arbeitsvertrag für Coding Agents

Diese Datei gilt für das gesamte Repository. Sie ist der kanonische Einstieg für
Codex und andere Coding Agents. `CLAUDE.md` enthält zusätzlich die ausführlichen
Produkt- und Architekturregeln; bei einem Widerspruch gilt die strengere Regel.

## Vor jeder Änderung

1. Lies `docs/STATUS.md` und die relevanten Abschnitte in `CLAUDE.md`.
2. Lies `docs/AI-WORKFLOW.md`. Bei neuem Verhalten, Architektur-, Datenmodell-
   oder Sicherheitsänderungen ist vor der Implementierung ein OpenSpec-Change
   unter `openspec/changes/<change-id>/` erforderlich.
3. Prüfe den Arbeitsbaum mit `git status --short`. Verändere oder entferne keine
   fremden, bereits vorhandenen Änderungen.
4. Suche zuerst nach bestehenden Interfaces, Tests und Konventionen. Erfinde
   keine zweite Abstraktion für dasselbe Problem.

## Unverhandelbare Produktgrenzen

- Audio, Transkripte und KI-Verarbeitung bleiben on-device. Keine Cloud-LLMs.
- Persistenter Inhalt liegt niemals unverschlüsselt auf dem Datenträger.
- Die KI bereinigt, segmentiert und sortiert; sie coacht, bewertet und erfindet
  nichts. Das Rohtranskript wird vor nachgelagerten Stufen dauerhaft gesichert.
- Features hängen von den Interfaces in `lib/domain/services/` ab, nicht direkt
  von Implementierungen in `lib/data/`.
- Änderungen an DB, Sync oder Crypto brauchen explizite Migrations-, Recovery-
  und Rückwärtskompatibilitätsbetrachtung im OpenSpec-Change.

## Implementierung und Verifikation

- Halte Änderungen klein und auf einen Change fokussiert. Keine beiläufigen
  Refactorings oder Dependency-Upgrades.
- Schreibe bzw. aktualisiere Tests zusammen mit beobachtbarem Verhalten.
- Synchronisiere die in `docs/Test-Suite.md` dokumentierten App/Python-Paare.
- Nutze `./scripts/check.sh` als plattformunabhängiges lokales CI-Gate. Unter
  PowerShell ist `./scripts/check.ps1` der schnelle Entwicklungsloop.
- Modell-, Audio-, Gesten- und native Änderungen benötigen zusätzlich die in
  `docs/Test-Suite.md` beschriebenen Real-/Gerätetests; dokumentiere, was nicht
  ausführbar war.
- Aktualisiere `docs/STATUS.md` nur bei einer tatsächlichen Statusänderung und
  dauerhafte Architekturregeln in `CLAUDE.md`. Keine Sitzungsprotokolle anlegen.

## Abschluss

- Prüfe Diff und Status, führe die passenden Checks aus und committe nur
  zusammengehörige Dateien.
- Die PR beschreibt **Warum**, OpenSpec-Change, Risiken, Tests und manuelle
  Verifikation. Ein Change wird erst nach erfolgreicher Auslieferung archiviert.

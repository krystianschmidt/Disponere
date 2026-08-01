# AI-Entwicklungsworkflow mit Codex und OpenSpec

Dieses Dokument definiert den gemeinsamen Ablauf für Mensch und AI. Die
Werkzeuge haben unterschiedliche Rollen:

- **OpenSpec** hält das beabsichtigte, überprüfbare Verhalten fest.
- **Codex** analysiert, implementiert und verifiziert innerhalb der Regeln aus
  `AGENTS.md` und `CLAUDE.md`.
- **GitHub/CI** ist das objektive Integrations-Gate; Chat-Verlauf ist keine
  Projektdokumentation.

## 1. Der richtige Einstieg

Neue AI-Sitzungen erhalten idealerweise nur Ziel, Randbedingungen und
Akzeptanzkriterien. Der Agent liest dann in dieser Reihenfolge:

1. [`AGENTS.md`](../AGENTS.md) — Arbeitsvertrag und Sicherheitsgrenzen
2. [`STATUS.md`](STATUS.md) — aktueller Stand und nächster Fokus
3. relevante Regeln in [`CLAUDE.md`](../CLAUDE.md)
4. bestehende Spezifikation unter [`openspec/specs/`](../openspec/specs/)
5. betroffene Implementierung und Tests

Prompts sollen das gewünschte Ergebnis beschreiben, nicht vorschnell eine
Implementierung diktieren. Geheimnisse, echte Nutzertexte und Produktionsdaten
gehören weder in Prompts noch in Issues, Specs, Logs oder Test-Fixtures.

## 2. Wann ein OpenSpec-Change nötig ist

Ein Change ist **pflichtig**, wenn mindestens einer dieser Punkte zutrifft:

- neues oder geändertes Nutzerverhalten;
- Änderung an Architektur, Domain-Verträgen, Persistenz, Sync oder Crypto;
- Datenschutz-, Sicherheits- oder Berechtigungsänderung;
- neue/entfernte Dependency, Plattformfähigkeit oder Betriebsanforderung;
- Bugfix, bei dem das korrekte Verhalten bisher nicht eindeutig spezifiziert ist.

Kein Change ist nötig für reine Tippfehler, Linkkorrekturen, Formatierung oder
eine interne Umbenennung ohne Verhaltensänderung. Auch dann gelten Tests und PR.

## 3. Change-Lebenszyklus

Verwende eine kurze, verbbasierte `change-id`, etwa `add-device-pairing`:

```text
openspec/changes/add-device-pairing/
├── proposal.md       # Problem, Ziel, Nicht-Ziele, Risiken
├── design.md         # technische Entscheidung und Alternativen (wenn nötig)
├── tasks.md          # kleine, prüfbare Implementierungsschritte
└── specs/
    └── <capability>/
        └── spec.md   # ADDED/MODIFIED/REMOVED Requirements + Scenarios
```

### Discover

- Ist-Zustand in Code, Tests, Specs und Git-Historie prüfen.
- Unklarheiten und Risiken benennen; keine Produktentscheidung erraten.
- Betroffene Capability und harte Grenzen bestimmen.

### Propose

- `proposal.md` mit Problem, Scope, Nicht-Zielen und Erfolgskriterien schreiben.
- Anforderungen als **MUST/SHALL** und jedes beobachtbare Verhalten mit
  mindestens einem **WHEN/THEN**-Szenario formulieren.
- In `design.md` Datenfluss, Fehlerfälle, Migration/Rollback, Datenschutz und
  verworfene Alternativen festhalten, sofern technisch relevant.
- `tasks.md` in Reihenfolge schreiben; Verifikation und Doku sind eigene Tasks.

### Implement

- Erst nach Review/Freigabe des Vorschlags implementieren.
- Einen Task nach dem anderen umsetzen; Checkbox erst nach Verifikation setzen.
- Tests bilden Szenarien ab. Bei Abweichung zuerst Spec/Entscheidung klären,
  nicht stillschweigend Code oder Akzeptanzkriterium passend machen.

### Verify und Archive

- `./scripts/check.sh` und alle change-spezifischen Checks ausführen.
- Diff gegen Proposal, Szenarien und harte Regeln prüfen.
- Nach Merge/Auslieferung den Change mit OpenSpec archivieren. Dabei werden die
  Deltas in die Baseline unter `openspec/specs/` übernommen. Nicht vorzeitig
  archivieren: offene Changes zeigen absichtlich laufende Arbeit.

## 4. Definition of Done

- Akzeptanzszenarien und Tasks sind erfüllt.
- Tests decken Happy Path, relevante Fehlerfälle und Datenschutzgrenzen ab.
- `flutter analyze` und `flutter test` sind grün.
- Migration, Recovery und Rollback sind bei persistenten Änderungen geklärt.
- Nutzer-/Betriebsdoku sowie `docs/STATUS.md` sind, falls betroffen, aktuell.
- Keine Secrets, personenbezogenen Daten, Build-Artefakte oder Modell-Dateien im
  Diff; PR verweist auf den OpenSpec-Change und nennt Rest-Risiken.

## 5. Review-Leitfragen für AI-Code

1. **Korrektheit:** Beweist ein Test jedes neue Szenario und den Fehlerpfad?
2. **Privacy:** Kann Klartext das Gerät, Logs oder unverschlüsselten Speicher
   erreichen?
3. **Datenhaltbarkeit:** Bleibt das Rohtranskript bei jedem Teilfehler erhalten?
4. **Architektur:** Zeigen Abhängigkeiten nach innen zu Domain-Interfaces?
5. **AI-Verhalten:** Gibt es Guards und deterministische Fallbacks gegen
   Halluzination, Übersetzung oder Prompt-Echo?
6. **Betrieb:** Sind Migration, Offline-Verhalten und Recovery berücksichtigt?
7. **Wartbarkeit:** Ist der kleinste verständliche Change umgesetzt, ohne zweite
   Wahrheit zwischen Code, Spec, Test und Python-Proxies?

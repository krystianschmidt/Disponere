# Dokumentation — Übersicht

Der schnelle Einstieg. Die Projekt-Regeln & der Phasenplan stehen in [`../CLAUDE.md`](../CLAUDE.md),
das interaktive Design-Mockup in [`../Stimme.dc.html`](../Stimme.dc.html).

Für AI-gestützte Änderungen sind [`../AGENTS.md`](../AGENTS.md) und
[`AI-WORKFLOW.md`](AI-WORKFLOW.md) die verbindlichen Einstiege. Die ausgelieferte
Spezifikations-Baseline und laufende Changes liegen unter
[`../openspec/`](../openspec/README.md).

## Struktur

- **[STATUS.md](STATUS.md)** — lebender Arbeitsstand (aktueller Fokus, was zuletzt lief, nächster Schritt). Zuerst lesen.
- **[App-Durchlaeufe.md](App-Durchlaeufe.md)** — Kurzüberblick: **was in der App passiert und wann was gespeichert wird** (Aufnahme→Notiz, Bearbeiten, Aufgaben, Löschen/Kaskaden, Absturz/Recovery). Der schnelle Verhaltens-Überblick.
- **[Test-Suite.md](Test-Suite.md)** — Übersicht: Host-Tests vs. PC-Real-Suite (echtes e5 + Ollama), was getestet wird, was auf dem PC installiert ist. Details: [`../test/README.md`](../test/README.md).
- **[Tooling-Setup.md](Tooling-Setup.md)** — PC-seitige Android-Build-Toolchain (Flutter SDK, Android SDK/NDK, CMake, JDK, Gradle, Ollama): was wofür gebraucht wird, wo es liegt, was Cache ist und gefahrlos gelöscht werden kann.
- **[AI-WORKFLOW.md](AI-WORKFLOW.md)** — Zusammenarbeit Codex + OpenSpec: Change-Pflicht, Ablauf, Definition of Done und Review-Leitfragen.

- **konzept/** — das *Warum*
  - [Konzept_KI-Sprachtagebuch_Plan.md](konzept/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Architektur, Datenschutz, Kategorien, Risiken
  - [Spike-Ergebnisse_Phase0.md](konzept/Spike-Ergebnisse_Phase0.md) — Modell-Entscheidungen (e5-Pivot, native libs, Qualität vs. Geräte)
  - [Pipeline-Kontrakt.md](konzept/Pipeline-Kontrakt.md) — **Zielbild pro Pipeline-Stufe** (Roh → Cleanup → Klassifizierung → Zusammenfassung): erlaubt/verboten, Anti-Beispiele. Prüfmaßstab bei Qualitätsproblemen
  - [Sicherheits-Register.md](konzept/Sicherheits-Register.md) — **alleinige Quelle für bewusste Klartext-Ausnahmen**: je Eintrag Risiko, Entscheidung, Fälligkeits-Gate. Vor „AP-4"/„Store" durchgehen

- **phase1/** — Lokaler MVP (✅ abgeschlossen & abgenommen 2026-07-08)
  - [Implementierung_Phase0-1_Lokaler-MVP.md](phase1/Implementierung_Phase0-1_Lokaler-MVP.md) — Leitfaden: Datenmodell, DB, Pipeline, UI, Tests, DoD
  - [Uebergabe_Phase1.md](phase1/Uebergabe_Phase1.md) — Phase-1-Snapshot & Stolperfallen
  - [Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) — Abnahme-Plan am Gerät (Gold-Set-Lauf, DoD-Checkliste, **Sign-off ✅**)
  - [Test-am-Geraet_Guide.md](phase1/Test-am-Geraet_Guide.md) — App aufs Gerät bringen, Test-Ringe, `flutter run`, Logs
  - [Verlauf_Phase1.md](phase1/Verlauf_Phase1.md) — **vollständiges Arbeitsprotokoll** (jede Runde, Messwerte, verworfene Ansätze, Geräte-Befunde). Zum Nachschlagen „warum ist das so / was wurde schon probiert"

- **phase2/** — Multi-Device + E2EE (**aktuell**; Geräte-Unabhängiges bereits umgesetzt)
  - [Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md) — **Einstieg Phase 2**: Stand (was schon steht / offen ist), Erkenntnisse, Verifikation. Zuerst lesen.
  - [Implementierung_Phase2_MultiDevice-E2EE.md](phase2/Implementierung_Phase2_MultiDevice-E2EE.md) — Bauplan: Sync, E2EE, Recovery, QR, voller Edit-Modus (AP-0…AP-8)
  - [AP3-Backend-Plan.md](phase2/AP3-Backend-Plan.md) — AP-3-Bauplan: voll self-hosted Backend (Docker: Postgres+GoTrue+PostgREST+PowerSync, EU), Magic-Link, DDL/Sync-Rules/Runbook (Bundle: [`../self-host/`](../self-host/README.md))
  - [Mehrsprachigkeit_Plan.md](phase2/Mehrsprachigkeit_Plan.md) — Umbauplan andere Sprachen (`language`-Achse + Settings-Sprachauswahl; kein Modell-Retraining)
  - [Verlauf_Phase2.md](phase2/Verlauf_Phase2.md) — **vollständiges Arbeitsprotokoll Phase 2** (alle Builds ab `.35`, AP-0…AP-2, Feature-Details, Geräte-Befunde; ausgelagert aus STATUS.md). Seit `.89` auch die **alleinige** Build-Historie — der Quelltext führt nur noch den aktuellen Tag.

- **design/** — Design & UI
  - [Design-Parity.md](design/Design-Parity.md) — Screen-für-Screen Mockup ([Stimme.dc.html](../Stimme.dc.html)) vs. App

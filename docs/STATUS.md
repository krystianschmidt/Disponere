# STATUS — lebender Arbeitsstand

> Der tägliche „wo stehen wir gerade"-Punkt. **Kurz halten (≤ 1 Bildschirm).**
> Am Ende jeder Session fortschreiben (Datum, Stand, nächster Schritt).
> **Vollständiges Änderungsprotokoll** (Builds, Befunde, verworfene Ansätze):
> Phase 0/1 → [phase1/Verlauf_Phase1.md](phase1/Verlauf_Phase1.md),
> Phase 2 → [phase2/Verlauf_Phase2.md](phase2/Verlauf_Phase2.md).

**Letztes Update:** 2026-07-23 · **Phase 1 ✅ abgenommen** · **Phase 2 läuft**
**Build:** `2026-07-23.78` · **356 Host-Tests grün** (+4 Crypto Host-skip) · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29

> ⚠️ **Offen (vor Store-Build zwingend):** Geräte-Builds laufen mit
> `--dart-define=DISPONERE_VERBOSE=true` → `vlog` schreibt Roh-Transkripte/Titel
> im Klartext ins Android-Log. Bewusst noch an für Geräte-Diagnose; muss vor dem
> Store raus (`TODO(phase3)` in [diagnostics.dart](../lib/core/diagnostics.dart)).

---

## Wo wir stehen

**Phase 1 (Lokaler MVP)** ist am Gerät abgenommen (Samsung, Android 12+): reden →
transkribieren → bereinigen → sortieren → farbige Timeline, on-device, verschlüsselt,
offline ([Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md)).

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen & steht:

- **Bearbeiten-Modus** (Text/Wort-Markierung pro Kategorie, Kategorie-Korrektur,
  Titel, Summary neu generieren) + **Markdown-Export**.
- **Aufgaben** — auto-erkannt + **manuell im Bearbeiten-Modus** anlegbar
  (zusammenhängender Bereich markieren → ✓; im Fließtext unterstrichen; `sourceText`-
  Anker; Langdruck → „Aufgabe entfernen"). „Zur Notiz"-Link / „Notiz gelöscht"-Hinweis.
- **Kategorien + Unterkategorien**, **Journal-Mehrfachauswahl**, app-weites Press-Feedback.
- **Live-Transkript** (Silence-segmentiert, am Gerät abgenommen).
- **Mehrsprachigkeit v1** (6 Sprachen de/en/es/fr/it/pt — eine Settings-Auswahl
  steuert UI + Pipeline; Klassifikation nativ pro Sprache; Deutsch byte-identisch).
- **Temporäre Aufnahmesprache** (Sprach-Chip pro Notiz; Wechsel während Aufnahme →
  verwerfen & neu).
- **E2EE-Fundament AP-0…AP-2** (echte `user_id`, Crypto-Layer geräteverifiziert,
  `EncryptedJournalRepository`-Decorator — isoliert gebaut, **noch nicht live**).
- **Verhaltens-Überblick der ganzen App:** [App-Durchlaeufe.md](App-Durchlaeufe.md).

**Best-Practice-Härtung `.78`** (verhaltensneutral): Bearbeiten-Draft-Logik in eine
reine, host-getestete [EditDraft](../lib/features/journal/edit_draft.dart)-Klasse
extrahiert; Edit-Commit **atomar** (`applyEntryEdit`, eine Transaktion); Lints
verschärft; CI-Workflow (analyze+test bei Push/PR).

## Nächster Schritt

Phase-2-Kern läuft. **AP-3 Backend geplant + Bundle gebaut** (`self-host/`: Docker,
Postgres+GoTrue+PostgREST+PowerSync, EU, Magic-Link) — [AP3-Backend-Plan.md](phase2/AP3-Backend-Plan.md).
**Als Nächstes:** Nutzer provisioniert die EU-Infra, dann **AP-4** (`connect()` +
E2EE-Decorator live schalten + Bestands-Migration Klartext→Chiffrat). Danach AP-5
(Recovery/Unlock-UX), AP-6 (QR-Kopplung). Reihenfolge & Details:
[phase2/Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md).

## Bekannte offene Punkte

- **Verbose-Logging** in Geräte-Builds (s. Warnung oben) — vor Store raus.
- **Native Klassifikations-Prototypen für eigene/umbenannte Kategorien +
  Unterkategorie-Auto-Zuordnung** (Phase 3) — Backlog in
  [Mehrsprachigkeit_Plan.md § Backlog](phase2/Mehrsprachigkeit_Plan.md).
- **Feinkalibrierung der Klassifikation je Sprache** (int8-Drift, Gold-Set) — Phase 3.
- **AP-4 noch nicht live** (Sync/E2EE-Flip + Migration).
- **Geräte-Test** der jüngsten Builds (`.76`–`.78`, Aufgaben-Feature) steht aus.
- Cleanup-Qualität ohne Auto-Test (flutter_gemma läuft nicht im Harness) — via
  `scratchpad/`-Proxies + `adb logcat`.

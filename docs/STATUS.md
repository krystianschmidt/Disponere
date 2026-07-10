# STATUS — lebender Arbeitsstand

> Der tägliche „wo stehen wir gerade"-Punkt. **Kurz halten (≤ 1 Bildschirm).**
> Am Ende jeder Session fortschreiben (Datum, Stand, nächster Schritt). Die
> ausführliche Historie/Übergabe steht in den Phasen-Snapshots, nicht hier.
> **Vollständiges Arbeitsprotokoll Phase 0/1** (jede Runde, verworfene Ansätze, Geräte-Befunde):
> [phase1/Verlauf_Phase1.md](phase1/Verlauf_Phase1.md).

**Letztes Update:** 2026-07-10 · **Phase 1 ✅ abgeschlossen & abgenommen** · **Phase 2 begonnen**
**Basis-Build:** `2026-07-10.35` · **238 Tests grün** · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29

---

## Wo wir stehen

**Phase 1 (Lokaler MVP) ist am Gerät abgenommen** (Samsung, Android 12+, sechs QC-Runden).
Die Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline läuft on-device,
verschlüsselt, offline. DoD-Checkliste komplett: [Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) §3.

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen und steht: **Edit-Modus** (Text
editieren, Wort-/Passagen-Markierung pro Kategorie, Kategorie-Korrektur, Summary neu generieren),
**Aufgaben-Tab** (auto + manuell, „Zur Notiz"-Link), **Kategorien + Unterkategorien**,
Android-Zurück-Navigation, Wellenform aus echtem PCM-Pegel.

**Vollständiger Stand + Reihenfolge des Offenen:** [phase2/Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md).

## Nächster Schritt

Phase-2-Kern beginnen — Reihenfolge in der [Übergabe](phase2/Uebergabe_Phase2.md) §3 /
[Implementierung](phase2/Implementierung_Phase2_MultiDevice-E2EE.md) (AP-0…AP-8):
**AP-0 stabile User-Identität → AP-1 Crypto-Layer → AP-2 E2EE-Repräsentation** (alles ohne
Backend testbar), dann Sync/Backend/QR. Parallel möglich: Markdown-Export (AP-7-Rest),
[Mehrsprachigkeit](phase2/Mehrsprachigkeit_Plan.md), Live-Transkript.

## Bekannte Lücken / Baustellen (weiterhin offen)

- **Cleanup-Qualität hat keinen Auto-Test** — `integration_test/pipeline_real_test.dart` ist `SKIP`
  (flutter_gemma läuft nicht im Harness). Prüfwege: `scratchpad/cleanup_probe.py` (Ollama-Proxy) +
  Gerätetest per `adb logcat`.
- **Transkription auf Main-Isolate** — betrifft nur den e5-Classifier (STT läuft im Worker-Isolate).
  Relevant für die gegateten Live-Kategorien (s.u.); Classifier-in-Isolate ist als `TODO(phase2)` vermerkt.
- **Live-Transkript** — ✅ **am Gerät abgenommen** (Build `2026-07-10.35`): Pseudo-Live, chunked
  Whisper im STT-Worker, **Silence-segmentiert** (committet nur an Sprechpausen via RMS-VAD
  `SilenceTracker`, `_maxPhraseBytes`-Kappung ~8 s), ein Decode/Tick, Halluzinations-Guards (kurze/
  stille Puffer nicht dekodieren), Vorschau wegwerfbar (nicht persistiert). Latenz-Tuning:
  `numThreads 2→4`, Kappung 20→8 s, Schwelle 0,08→0,10/300 ms. **Grenze bewusst akzeptiert:** nie
  „sofort" wie Streaming-Tastaturen — Whisper ist ~0,6× Echtzeit + nicht streaming. Echtes
  Wort-für-Wort bräuchte ein **Streaming-Transducer** (sherpa `OnlineRecognizer`) als 2. Modell —
  zurückgestellt (Lizenz/Pro-Sprache, CLAUDE.md-Entscheidung). Live-Kategorie-Chips optional/gegatet
  (`DISPONERE_LIVE_CATEGORIES`, Default AUS — e5 läuft auf Main).
- **`cleanupOldModels()` ist best-effort** — bei stillem Fehlschlag alte Modell-Dateien manuell (App-Deinstall).
- **Klassifikator-Rest-Grenze** — mehrdeutige Einzelsätze kippen am Gerät durch int8-Drift knapp
  daneben; nicht schwellbar, Korrektur via Edit-Modus (siehe [Übergabe](phase2/Uebergabe_Phase2.md) §4).
- **Diagnose-Logs geben Nutzerinhalt aus** — per `kVerboseLog` gegatet, Default an fürs Testen;
  Produktion: `--dart-define=DISPONERE_VERBOSE=false`.

## Doku-Update fällig? (siehe CLAUDE.md → „Doku aktuell halten")

- [ ] Aufgabe fertig / Stand geändert → diese Datei
- [ ] Architektur-/Modell-Entscheidung → `CLAUDE.md` (+ ggf. `konzept/Spike-Ergebnisse_Phase0.md`)
- [ ] Phase abgeschlossen → `phase<N+1>/Uebergabe_Phase<N+1>.md`

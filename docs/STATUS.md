# STATUS — lebender Arbeitsstand

> Der tägliche „wo stehen wir gerade"-Punkt. **Kurz halten (≤ 1 Bildschirm).**
> Am Ende jeder Session fortschreiben (Datum, Stand, nächster Schritt). Die
> ausführliche Historie/Übergabe steht in den Phasen-Snapshots, nicht hier.
> **Vollständiges Arbeitsprotokoll Phase 0/1** (jede Runde, verworfene Ansätze, Geräte-Befunde):
> [phase1/Verlauf_Phase1.md](phase1/Verlauf_Phase1.md).

**Letztes Update:** 2026-07-11 · **Phase 1 ✅ abgeschlossen & abgenommen** · **Phase 2 begonnen**
**Basis-Build:** `2026-07-12.42` · **287 Tests grün** · `flutter analyze` sauber · Gold 63/65 · Neutral 29/29

---

## Wo wir stehen

**Phase 1 (Lokaler MVP) ist am Gerät abgenommen** (Samsung, Android 12+, sechs QC-Runden).
Die Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline läuft on-device,
verschlüsselt, offline. DoD-Checkliste komplett: [Qualitaetspruefung_Phase1.md](phase1/Qualitaetspruefung_Phase1.md) §3.

**Phase 2 läuft** — das Geräte-Unabhängige ist vorgezogen und steht: **Edit-Modus** (Text
editieren, Wort-/Passagen-Markierung pro Kategorie, Kategorie-Korrektur, Summary neu generieren),
**Aufgaben-Tab** (auto + manuell, „Zur Notiz"-Link), **Kategorien + Unterkategorien**,
Android-Zurück-Navigation, Wellenform aus echtem PCM-Pegel, **Live-Transkript** (Silence-
segmentiert, am Gerät abgenommen) und **Mehrsprachigkeit v1** (6 Sprachen de/en/es/fr/it/pt:
Settings-Auswahl steuert UI + Pipeline; [Plan/Details](phase2/Mehrsprachigkeit_Plan.md)).

**Vollständiger Stand + Reihenfolge des Offenen:** [phase2/Uebergabe_Phase2.md](phase2/Uebergabe_Phase2.md).

## Nächster Schritt

Phase-2-Kern beginnen — Reihenfolge in der [Übergabe](phase2/Uebergabe_Phase2.md) §3 /
[Implementierung](phase2/Implementierung_Phase2_MultiDevice-E2EE.md) (AP-0…AP-8):
**AP-0 stabile User-Identität → AP-1 Crypto-Layer → AP-2 E2EE-Repräsentation** (alles ohne
Backend testbar), dann Sync/Backend/QR. Parallel möglich: Markdown-Export (AP-7-Rest).
Mehrsprachigkeit v1 ✅, Live-Transkript ✅ und die **Pipeline-Stabilisierung** (native Klassifikation +
LLM-Aufgaben, Build `.37`) sind umgesetzt. **Geräte-Test des Fix steht aus:** IT tagebuch-artig
sprechen (z. B. „Oggi ho litigato con mia moglie per i soldi, poi sono andato a correre" → Relazioni +
Salute; „Devo pagare la bolletta" → Aufgabe) + DE-Regression prüfen. Danach: Feinkalibrierung je
Sprache (Phase 3).

## Mehrsprachiger Geräte-Test 2026-07-11 (Build `.38`) — Befund & Fixe

Gleicher Text in 6 Sprachen aufgenommen, Logs analysiert:
- **Roh-Transkript (Whisper) in JEDER Sprache perfekt** (null Zeichenfehler). Cleanup/Summary/Kategorien
  in allen Sprachen brauchbar; native Klassifikation wirkt (Kategorien werden vergeben).
- **Zeichenfehler behoben:** Qwen reichte bei Akzenten byte-level-BPE-Platzhalter durch (í→ÃŃ, ß→ÃŁ,
  È→ÃĪ; teils Latin-1 é→Ã©). `fixMojibake` deckte nur de-Umlaute → jetzt **alle Latin-Akzente**
  (generiert+verifiziert, gemischter Text bleibt heil).
- **Aufgaben-Parser gehärtet:** ES/IT/FR-Task-Extraktion schlug fehl („kein JSON-Array") — das 1.5B-Qwen
  gab Prosa/bare Zahlen statt `[…]`. der damalige Parser akzeptierte auch bare Zahlen (in `.41` dann ganz durch die Hybrid-Erkennung ersetzt). **Rest-Grenze:**
  liefert das Modell reine Prosa, gibt es weiter 0 Aufgaben; EN neigt zu Über-Selektion (1 von 2 Tasks
  unpassend). Non-de-Task-Qualität bleibt geräte-abhängig (`TODO(phase3)` Prompt-Tuning).
- **Offen — Geschwindigkeit (eigenes Thema):** lange Einträge dauern 3–4,5 min. Transkribieren 2–3 min
  **und** Bereinigen 2–4 min. Nutzer-Idee „Roh-STT via Live-Transkript überspringen" ist real (~40 %),
  aber Architektur-Umbau mit Qualitäts-Risiko (Live committet bei Dauerreden an 8-s-Kappung → Bruchstellen);
  **größerer Hebel wäre das Bereinigen.** Braucht einen eigenen Plan + Geräte-A/B.

## Update Build `.39`/`.40`/`.41`/`.42` (2026-07-12)

- **Aufgaben: LLM für ALLE Sprachen** (inkl. Deutsch). Der gleiche Text ergab de=1 Aufgabe (Regex),
  EN/ES=3 (LLM) — die Regex unterschätzt. Deutsch nutzt jetzt auch `extractTasks`; die Regex ist
  deaktiviert (`autoTasks:false`), bleibt für Rollback bis zur Geräte-Bestätigung (dann löschen).
- **`.41` Aufgaben-Erkennung ist jetzt HYBRID:** deterministischer Intent-Marker-Vorfilter je
  Sprache (`LanguageConfig.taskMarkers` minus `taskExcludeMarkers`, hohe Recall) + LLM-ja/nein je
  Kandidat (`extractTasks`, Ausgabe 1/0). Löst die instabile Listen-Auswahl ab (verpasste am Gerät
  die Finanzen-Aufgabe). PC-Messung de 6/6 · es 3/3 Recall UND Precision (fängt die möchte-/
  einkaufen-Aufgabe, weist Vergangenheit/Redewendung/Wunsch ab); nur Kandidaten gehen an den LLM
  (spart Zeit). Verifizieren via `scratchpad/task_hybrid.py`.
- **Aufgaben-Tab-Navigation** (`tasksOpenListProvider`): Re-Tap auf den Tab in einer Kategorie führt
  zur Übersicht; Android-Zurück in einer Kategorie geht erst zur Übersicht, nicht auf Aufnehmen.
- **Kategorien non-de:** Nutzer-Entscheid = **native Per-Sprache-Kalibrierung (Phase 3)**. PC-Befund:
  die ES-Prototypen trennen kaum (Scores ~0,86, Trabajo *ties* den Sieger in 3/5 Sätzen) → Geräte-
  int8-Drift kippt alles auf Trabajo. Pivot-zu-Deutsch wurde erwogen und verworfen. TODO(phase3):
  Gold-Set + Prototyp-Nachschärfung + Margen-Sweep je Sprache (`scratchpad/es_investigate.py` als Start).

- **`.42` Kontrast-Fix:** primäre Aktions-Buttons ('Im Journal speichern', 'Fertig' im Bearbeiten-
  Modus, 'sortieren & speichern') nutzten `c.text` als Fill + `c.onAccent` als Label → auf hellen
  Themes (Hell/Papier/Ruhe/Tagesverlauf-Tag) dunkel auf dunkel. Label jetzt `c.bg` (auf dunklen no-op).
- **`.42` Aufräumen:** die überholte Listen-Auswahl (`parseTaskIndices`, `taskPrompt`) entfernt; die
  de-Regex (`task_extraction.dart`/`autoTasks`) als vestigialer Rollback mit `TODO(phase3)` markiert.
- **Aufzählungs-Split (Ansatz A) = eigener Branch (offen):** eine Aufzählung mit gemischten Kategorien
  ('einkaufen, Wäsche waschen und Stromrechnung bezahlen') soll bei der SEGMENTIERUNG feiner getrennt
  werden, damit Klassifikation/Färbung/Aufgaben jedes Item einzeln behandeln (LLM-Split verworfen: das
  1.5B erfindet). `TODO(phase3)` in `text_utils.splitSentences`.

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
- **Mehrsprachige Pipeline stabilisiert** (Build `.37`, Branch `feature/pipeline-multilingual`):
  Klassifikation läuft **nativ pro Aufnahme-Sprache** (behebt die non-de-Über-Ablehnung; PC-Messung
  IT/ES/FR 0→100 %), Auto-Aufgaben **universell** (LLM-Schritt non-de, de=Regex bis validiert),
  **Sprach-Tests über alle 6 Configs** (286 grün). Details:
  [Mehrsprachigkeit_Plan §✅ Behoben](phase2/Mehrsprachigkeit_Plan.md). **Offen (Phase 3):**
  Feinkalibrierung je Sprache am Gerät (volles Gold-Set/Margen-Sweep, int8-Drift); Deutsch-Aufgaben
  auf LLM vereinheitlichen, sobald LLM ≥ Regex belegt; **Geräte-Test des Fix (IT tagebuch-artig +
  DE-Regression) steht aus**.
- **Diagnose-Logs geben Nutzerinhalt aus** — per `kVerboseLog` gegatet, Default an fürs Testen;
  Produktion: `--dart-define=DISPONERE_VERBOSE=false`.

## Doku-Update fällig? (siehe CLAUDE.md → „Doku aktuell halten")

- [ ] Aufgabe fertig / Stand geändert → diese Datei
- [ ] Architektur-/Modell-Entscheidung → `CLAUDE.md` (+ ggf. `konzept/Spike-Ergebnisse_Phase0.md`)
- [ ] Phase abgeschlossen → `phase<N+1>/Uebergabe_Phase<N+1>.md`

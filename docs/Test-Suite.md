# Test-Suite — Übersicht (kurz)

Ziel: die Pipeline **reden → bereinigen → einordnen → zusammenfassen** prüfen,
ohne jedes Mal am Gerät aufzunehmen. Zwei Welten:

| Welt | Läuft über | Prüft | Geschwindigkeit |
|---|---|---|---|
| **Host-Tests** (`flutter test`) | reiner Dart-Code, keine Modelle | Verdrahtung + Entscheidungs-/Guard-Logik (byte-identisch zur App) | < 1 s, deterministisch |
| **PC-Real-Suite** (`scratchpad/*.py`) | **echtes e5** (onnxruntime) + **Qwen** (Ollama) | echte Modell-Qualität: Bereinigung, Einordnung, Zusammenfassung | Minuten |

Die Fake-Tests sagen „ist die Logik richtig", die Real-Suite sagt „ist das
Ergebnis gut". Beides zusammen fängt kaputte Bereinigung **und** falsche
Einordnung **und** Halluzinationen — auf dem PC.

## Was getestet wird

**Host (`flutter test`):**
- `test/cleanup/cleanup_corpus_test.dart` — simulierte (auch kaputte) Modell-Ausgaben → richtige Annahme/Ablehnung/Fallback (kaputtes JSON, Mojibake, Englisch, falsche Bullet-Anzahl).
- `test/pipeline/pipeline_corpus_test.dart` + `pipeline_test.dart` — volle Pipeline mit Fakes: neutral-only → Summary ohne Kategorie, Beschränkung, **1:1 Bullet↔Kategorie**, Fail-per-Stufe (Rohtranskript überlebt).
- `test/pipeline/pipeline_resume_test.dart` + `test/repository/{in_memory,encrypted,powersync}_repository_test.dart` — atomarer finaler Paket-Commit: Erfolg, injizierter Fehler/Rollback, unveränderter Rohtranskript-Anker und Ersatz nur der betroffenen Statements.
- `test/features/{minimize,recovery,recording_lifecycle,persistence_failure}_test.dart` — anchor-first Queue ohne Pump-Race, Single-Flight-Retry bei überlappenden Aufrufen, Cancel/Clear während blockiertem Anker-Read, statusgerechter STT-/Rohtranskript-Retry einschließlich erhaltener Kategorie-/Unterkategorie-Beschränkung, `ready`-Ergebnis-Lade-Retry ohne Pipeline-/Task-Writes, Route-Abbau während offenem Anchor-Write, Recovery bestehender Statuszeilen, WAV-Besitz bei Cancel/System-Zurück/Sprachwechsel/Dispose/Übergabe sowie verpflichtende `Result`-UX und Bootstrap-Fehler.
- `test/core/markdown_share_test.dart` + `test/features/detail_markdown_test.dart` — echte Temp-Dateien mit kollisionsfreien internen Namen, enger Startup-Sweep, Löschung bei Share-Erfolg/-Fehler und sichtbare Fehlerpropagation im Detail-Screen.
- `test/classifier/…` — Gold-Set gegen den Keyword-Fake.
- `test/cleanup/extract_tasks_test.dart` — Hybrid-Aufgaben-Erkennung: deterministischer Marker-Vorfilter (`taskCandidateIndices`) + binäre Modell-Antwort (`isTaskAnswer`, 1/0). (Die alte rein-deutsche Regex `task_extraction.dart` samt Test wurde `.78` entfernt.)
- `test/cleanup/cleanup_text_test.dart` — Textnachbearbeitung: Anmerkungen/Zögerlaute (ähm/öhm/hm) raus, Mojibake-Reparatur, Deutsch-Guard.
- **Bearbeiten-Modus & Aufgaben** (der Teil mit den meisten Randbedingungen):
  - `test/features/edit_draft_test.dart` — die **reine** Draft-Logik ([EditDraft](../lib/features/journal/edit_draft.dart)):
    Wort-Marks (eine Farbe pro Wort, Übermalen **und Zurückholen**), Aufgaben-Auswahl
    (zusammenhängend, Sperre vor bestehenden Aufgaben, Abbrechen stellt den Vorzustand her),
    Tag-Sperre, Text-Remap, Commit-Datenbau + **Randfälle** (Modus-Wechsel, leerer Text,
    veraltete Wort-Indizes nach Textänderung).
  - `test/features/detail_task_edit_test.dart` — Aufgaben am Widget: Hinzufügen (markieren → ✓),
    ✕-Sprechblase (öffnen/schließen), **Lösch-Modus** (Sheet → antippen → ✕, Modus bleibt),
    Sperren mit Hinweis, **Verwerfen darf nichts löschen/anlegen**.
  - `test/features/detail_edit_layout_test.dart` — **misst** die Textfläche in Textfeld,
    Pinsel-Ansicht und Aufgaben-Auswahl: identisch (sonst bricht der Text beim Umschalten neu um).
  - `test/core/{word_marks,task_marks,rich_marks}_test.dart` — die puren Helfer darunter
    (Wort-Zuordnung, Aufgaben-Anker/Sperrwörter, Span-Aufbau).

**PC-Real (`python scratchpad/real_suite.py`):**
- **Teil A** (`--gold`, nur e5, schnell): **65 gelabelte Sätze (inkl. schwerer Alltagsformulierungen + Sätze aus echten Geräte-Aufnahmen) + 29 Neutralfälle** (inkl. 4 Anker gegen Geräte-Finanzen-Drift) mit dem echten e5-Modell → Trefferquote + Neutral-Ablehnung. Stand: **63/65 (96,9 %) / 29/29 (100 %)** (Ziel 85 % / 100 %). Tuning: Prototypen bzw. Margen in `e5_classifier.py` (SYNC `category.dart`) → `--gold` neu. **Immer messen.** Sicherer Marge-Hebel = per-Kategorie (`kFinanzenNeutralMargin` 0,009); **Prototypen NICHT „boosten"** (globaler Attraktor → Geräte-Whack-a-mole).
- **Teil B** (volle Kette, Ollama+e5): pro Szenario `ROH → BEREINIGT → e5-Kategorie pro Satz → BULLETS`, mit Soll/Ist-Abgleich. Enthält **lange Monologe** (> 450 Zeichen → echter Cleanup-Chunk-Pfad) und die **3 echten Geräte-Transkripte** („GERÄT 1–3", wörtlich aus logcat 2026-07-05 — der Realitäts-Anker: bestehen diese, spiegelt der PC das Handy). `--only <Text>` filtert Szenarien.
- `python scratchpad/quality_suite.py` — nur Cleanup/Summary (Ollama) mit Zusicherungen (Deutsch, Fakt-Erhalt, keine Erfindung).

> **Ollama ist trotz greedy NICHT lauf-stabil** (gemessen 2026-07-06): dieselbe
> Anfrage liefert je nach KV-Cache-Zustand (warm/frisch geladen) verschiedene —
> gute wie halluzinierte — Ausgaben. `seed=42` ist in `cleanup_probe.py` gepinnt.
> Konsequenz: EIN Suite-Lauf beweist keine Prompt-Regression; harte LLM-Fehler
> erst nach Wiederholung mit frischem Load (`ollama stop qwen2.5:1.5b`) bewerten.
> Der e5-Teil (`--gold`) ist deterministisch und davon nicht betroffen.

## Wo die Beispieltexte stehen

- Host: `test/support/test_data.dart` (`goldenCases`, `goldenNeutralCases`, `spokenScenarios`, `pipelineEdgeScenarios`) + die Korpora in `cleanup_corpus_test.dart`.
- PC-Real: `scratchpad/real_suite.py` (`GOLD`, `GOLD_NEUTRAL`, `CHAIN`).
- Kategorie-/Neutral-Config unter Test: `scratchpad/e5_classifier.py` (SYNC mit `lib/domain/models/category.dart` + `embedding_classifier.dart`).

> **SYNC-Paare** — beide Seiten ändern, sonst driftet die Wahrheit (Kommentare markieren es):
> - Prototypen + Margen: `lib/domain/models/category.dart` ↔ `scratchpad/e5_classifier.py`
> - Aufgaben-Marker/Ausschlüsse: `lib/core/lang/language_config.dart` (`taskMarkers`/`taskExcludeMarkers`) ↔ `scratchpad/quality_suite.py`
> - Cleanup-/Summary-Prompts: `lib/data/cleanup/gemma_cleanup_service.dart` ↔ `scratchpad/cleanup_probe.py`

Der Change `haerte-kritische-datenpfade` ändert weder Modell-, Prompt-,
Klassifikations- noch Sprachlogik; keines dieser App/Python-SYNC-Paare ist
fachlich betroffen.

## Was auf dem PC installiert ist (und wo)

- **pip-Pakete** in der pyenv-Python 3.10 (`$env:USERPROFILE\.pyenv\pyenv-win\versions\3.10.0\lib\site-packages`): `onnxruntime` 1.23.2, `numpy` 2.2.6, `tokenizers` 0.23.1. → `pip install -r scratchpad/requirements.txt`.
- **e5-Modell** (beim 1. Lauf geladen, gitignored): `scratchpad/models/e5_base_int8.onnx` (266 MB) + `e5_base_tokenizer.json` (17 MB). Dieselbe ONNX-Datei wie am Gerät.
- **Ollama** (Dienst auf `http://localhost:11434`) mit `qwen2.5:1.5b` — war schon da; `ollama pull qwen2.5:1.5b` falls nicht.

## Am Gerät bleibt

Nur noch **Transkription (STT, nicht proxybar)** + ein **Bestätigungs-Lauf** von
e5/Cleanup/Summary. Nicht mehr das Aufspüren kaputter Zusammenfassungen oder
Fehl­einordnungen — das geht jetzt auf dem PC.

# Test-Setup — die ganze Pipeline ohne Mikro, Modelle oder Geräte

Damit lässt sich die komplette Kette **reden → transkribieren → bereinigen →
sortieren → speichern** auf dem Host (`flutter test`) prüfen — deterministisch,
in <1 s, ohne einzusprechen und ohne die schweren On-Device-Modelle.

```bash
flutter test                 # alles
flutter test -r expanded     # mit Gold-Set-Protokoll (Trefferquote pro Satz)
```

## Was ist host-testbar — und was bleibt Gerät?

Die Pipeline zerfällt in zwei Sorten Logik. Diese Grenze bestimmt, was hier
„aussagekräftig" testbar ist:

1. **Deterministischer Dart-Code — läuft im Test BYTE-IDENTISCH wie in der App.**
   Chunking, JSON-Parsing, Deutsch-Guard (`looksGerman`), Mojibake-Reparatur,
   Füllwort-/Anmerkungs-Filter, die Annahme/Ablehnung-Entscheidungen
   (`GemmaCleanupService.acceptCleanedChunk` / `.acceptSummary` — genau die
   Funktionen, die `clean()`/`summarize()` aufrufen), die 1:1-Bullet↔Kategorie-
   Zuordnung, „immer eine Zusammenfassung", Beschränkung, Fail-per-Stufe. Wird
   hier mit **simulierten Roh-Transkripten und simulierten (kaputten) Modell-
   Ausgaben** voll geprüft (`cleanup/cleanup_corpus_test.dart`,
   `pipeline/pipeline_corpus_test.dart`).
2. **Das echte Modell-Verhalten (Qwen-Cleanup, e5-Klassifikation).** Läuft NICHT
   im `flutter test`-Harness (native Runtimes). Zwei Wege:
   - **Cleanup + Zusammenfassung** → PC-Proxy **`scratchpad/quality_suite.py`**
     (Ollama `qwen2.5:1.5b`, dieselben Prompts) mit automatischen Zusicherungen
     (Deutsch bleibt, Fakt-Erhalt, keine Erfindung, Bullet-Anzahl). Fängt „plötzlich
     Englisch / Halluzination / kaputte Zusammenfassung" ohne Einsprechen.
   - **Klassifikation (echtes e5) auf dem PC** → **`scratchpad/real_suite.py`** lädt
     DASSELBE ONNX-Modell wie das Gerät und bildet `EmbeddingClassifier` 1:1 nach
     (`scratchpad/e5_classifier.py`: gleiche Prototypen/Neutral/Marge/Präfixe/
     Pooling). Misst die **Gold-Set-Genauigkeit real** (statt Keyword-Fake) und
     fährt die **volle Kette** ROH → Cleanup (Ollama) → e5-Kategorie pro Satz →
     Summary (Ollama). Am Gerät bleibt dann nur der Bestätigungs-Lauf
     (`integration_test/classifier_real_test.dart`).
   Die Ollama/PC-Läufe sind **nicht byte-identisch** zum On-Device-`.task`-Qwen (e5
   ist dieselbe ONNX-Datei) — der schnelle PC-Loop; finale Wahrheit bleibt das Gerät.

   Setup der PC-Suiten: `pip install -r scratchpad/requirements.txt`, Ollama +
   `ollama pull qwen2.5:1.5b`. Das e5-Modell (~266 MB) lädt beim 1. Lauf nach
   `scratchpad/models/`.

## Bausteine

| Datei | Rolle |
|---|---|
| `support/test_data.dart` | Kategorien mit **stabilen IDs**, gelabeltes Gold-Set + Neutral-Set (keyword-freundliche Teilmenge — der autoritative Real-Eval (65+29) liegt in `scratchpad/real_suite.py`), „eingesprochene" Happy-Szenarien **und Randfall-Szenarien** (`pipelineEdgeScenarios`) |
| `support/fakes.dart` | Fakes hinter den Domain-Interfaces: `FakeTranscriptionService`, regelbasierter `FakeCleanupService`, deterministischer `KeywordClassifier` — alle mit Fehler-Injektion |
| `support/in_memory_repository.dart` | `JournalRepository` komplett im RAM (kein SQLCipher) |
| `support/classifier_harness.dart` | Wiederverwendbares Gold-Set-Harness für **jeden** `Classifier` |
| `support/test_database.dart` | Echte PowerSync-DB, **unverschlüsselt**, für den Repo-Smoke-Test |
| `cleanup/cleanup_text_test.dart` | Atomare Cleanup-Helfer (stripAnnotations/fixMojibake/stripFillers/looksGerman/parseBullets) |
| `cleanup/cleanup_corpus_test.dart` | **Korpus simulierter Modell-Ausgaben** → `acceptCleanedChunk`/`acceptSummary` (kaputtes JSON, Mojibake, Englisch, falsche Bullet-Anzahl → richtige Annahme/Ablehnung/Fallback) |
| `pipeline/pipeline_test.dart` | Ende-zu-Ende: Happy-Path + Fail-per-Stufe (Rohtranskript überlebt) |
| `pipeline/pipeline_corpus_test.dart` | **Orchestrierungs-Invarianten** über die Randfälle: neutral-only → keine Kategorie aber Summary da; Beschränkung; **1:1 Bullet↔Kategorie** |
| `classifier/classifier_golden_test.dart` | Trefferquote des Classifiers gegen das Gold-Set |
| `repository/*` | Contract-Tests In-Memory + Smoke-Test echtes PowerSync-Repo |
| `../scratchpad/quality_suite.py` | **Modell-Proxy** (Ollama): echte Cleanup-/Summary-Prompts + Zusicherungen. Der PC-Loop für Prompt-Qualität ohne Einsprechen |
| `../scratchpad/e5_classifier.py` | **Echtes e5** in Python — 1:1-Nachbau von `EmbeddingClassifier` (dasselbe ONNX-Modell); lädt Modell/Tokenizer beim 1. Lauf |
| `../scratchpad/real_suite.py` | **Volle Real-Kette auf dem PC**: e5-Gold-Set (echt) + ROH→Cleanup→e5-Kategorie→Summary mit den echten Modellen |

Warum Fakes hinter den Interfaces? Die Pipeline kennt nur die Abstraktionen aus
`domain/services/`. Ein Modell-/Implementierungswechsel in `data/` ändert die
Tests **nicht** — man hängt die neue Implementierung hinter dasselbe Interface.

## Verschlüsselung

In Tests **aus** (`support/test_database.dart`): SQLCipher ist im Host-`flutter
test` die bekannte Stolperstelle. Die Repo-Logik ist davon unabhängig (In-Memory
deckt sie voll ab; der PowerSync-Smoke-Test läuft unverschlüsselt). In der **App**
bleibt die Verschlüsselung immer an (`lib/core/db/database.dart`) — die DB-Crypto
wird auf dem Gerät / im `integration_test` verifiziert, nicht hier.

## Ein Modell tauschen und „über Tests" bewerten

Beispiel Classifier (e5-base → anderes Embedding-Modell):

1. Aktuelle Quote festhalten: `python scratchpad/real_suite.py --gold`
   (echtes Modell, 65+29 Fälle) — das ist die Referenzzahl.
2. Neue Implementierung hinter `Classifier` (in `data/classifier/`) bauen;
   PC-Seite in `scratchpad/e5_classifier.py` analog anpassen.
3. Dieselben Fixtures laufen lassen — der einzige Unterschied ist, welche
   Implementierung hinter dem Interface steckt:

   ```dart
   // Host (Fake, schnell, deterministisch):
   final report = await runClassifierGoldenSet(KeywordClassifier());

   // Gerät (echtes Modell, in integration_test/):
   final report = await runClassifierGoldenSet(EmbeddingClassifier());
   print(report.pretty());
   expect(report.accuracy, greaterThanOrEqualTo(0.85));
   ```

4. Quoten vor/nach vergleichen. Gold-Set erweitern? Reale Fälle in
   `scratchpad/real_suite.py` (GOLD/CHAIN) ergänzen; keyword-taugliche Sätze
   zusätzlich in `goldenCases` (`support/test_data.dart`).

Cleanup-/Transcription-Modelle analog: echte Implementierung hinter das Interface,
gegen dieselben Szenarien prüfen (`quality_suite.py`/`real_suite.py` für die
Modell-Qualität am PC; `integration_test/` am Gerät). Die Logik- und
Orchestrierungs-Tests hier auf dem Host ändern sich beim Modell-Tausch NICHT.

# Übergabeprotokoll — Start Phase 1 (Lokaler MVP)

> **Für die neue Claude-Session:** Lies zuerst [CLAUDE.md](../../CLAUDE.md) (wird
> ohnehin automatisch geladen), dann dieses Protokoll und
> [Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md). Danach kannst du
> direkt mit „Aufgabe 1" unten anfangen. **Phase 0 ist abgeschlossen und
> verifiziert** (alle Spikes laufen auf dem Galaxy S9 / Android 10).

Stand: 2026-06-26 · `flutter analyze` sauber · Unit-Test grün.

> **Aktualisierung (2026-07-03):** Dies ist der Snapshot zum **Start** von Phase 1.
> Die Aufgaben 1–9 sind inzwischen umgesetzt; gearbeitet wird an Qualitäts-Härtung.
> Einige Angaben unten sind überholt — aktuell gilt: **Whisper small** (nicht base),
> **e5-base** (nicht e5-small), **Classifier-Marge 0.004**, **Summary extraktiv**
> (kein LLM), Schrift **lokal gebündelt** (kein google_fonts), `record ^7.1.0`,
> `sherpa_onnx ^1.10.30`, Deploy per `flutter run --release` (Debug OOMt). Lebender
> Stand: [STATUS.md](../STATUS.md).

---

## 1. Was Phase 1 erreichen soll

Eine **durchgehende, vertikale Kette** auf einem Gerät:

```
reden → transkribieren → bereinigen/segmentieren → sortieren → farbige Timeline
```

**Definition of Done (aus CLAUDE.md):** reden → sortierte, farbige Timeline,
Rohtranskript einsehbar, Kategorien korrigierbar, alles verschlüsselt offline,
**kein Sync** (`db.connect()` bleibt weg).

**Bau es vertikal:** lieber früh eine hässliche, durchgehende Kette als jede
Stufe perfekt einzeln. Sobald der Loop einmal läuft, die schwächste Stelle
zuerst verbessern.

---

## 2. Umgebung & Befehle

- `flutter` ist **nicht** im PATH. In der Bash-Tool-Shell voranstellen:
  ```bash
  export PATH="$PATH:$HOME/fvm/default/bin:$HOME/flutter/bin"
  ```
- Flutter 3.44.4 stable · Dart-SDK-Constraint `>=3.12.0`.
- **Geräte-Floor seit 2026-06-27: Android 12+ Mittelklasse (~2021+, 6–8 GB RAM).**
  Der alte S9 (`SM-G960F`, Android 10) liegt **unter** dem Floor und ist **nicht**
  mehr das maßgebliche Testgerät — Whisper small / Qwen 1.5B laufen dort vmtl. nicht.
  Auf einem Android-12+-Gerät verifizieren. Device-id via `adb devices -l` holen.
- Paket-ID: `com.disponere.disponere`.
- adb liegt unter `~/AppData/Local/Android/Sdk/platform-tools/adb.exe`.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --target-platform android-arm64
flutter install --debug -d <device-id>   # device-id aus `adb devices -l`
# Logcat bei Crash: adb -s <device-id> logcat -d | grep -iE "flutter|FATAL"
```

> **Verifizieren heißt: auf dem Gerät fahren, nicht nur `flutter test`.** Build →
> install → App auf dem S9 durch den echten Flow treiben → beobachten. Tests sind
> Beiwerk.

---

## 3. Was schon steht (NICHT neu bauen)

| Bereich | Datei(en) | Status |
|---|---|---|
| Verschlüsselte DB (SQLCipher) + Schlüssel im Secure Storage | `lib/core/db/database.dart`, `schema.dart` | ✅ fertig |
| Riverpod-DI (alle Provider verdrahtet) | `lib/core/di/providers.dart` | ✅ fertig |
| `Result<T>` = Ok\|Err | `lib/core/result.dart` | ✅ fertig |
| Domain-Modelle (Recording, Statement, Category, ProcessingStatus) | `lib/domain/models/` | ✅ fertig |
| Abstrakte Interfaces (Transcription/Cleanup/Classifier/Repository) | `lib/domain/services/` | ✅ fertig |
| Pipeline-Orchestrierung (Stream<PipelineEvent>, fail-per-Stufe, Rohtranskript zuerst) | `lib/pipeline/pipeline.dart` | ✅ fertig |
| Repository-Implementierung (PowerSync) | `lib/data/repository/powersync_journal_repository.dart` | ✅ fertig |
| Default-Kategorien (7, mit Farben + Beschreibung) | `lib/domain/models/category.dart` | ✅ fertig |
| UI-Gerüst: Home, Journal, Tasks, Recording, Processing, Result, Typing | `lib/features/{home,journal,tasks,capture,shell}/` | ⚠️ existiert, **nicht** an Pipeline verdrahtet |
| Spike-Werkbank (Referenz-Implementierungen) | `lib/features/spikes/` | ✅ fertig, dient als Vorlage |

**App-Einstieg:** `main.dart` → `DisponereApp` → `ShellScreen` (Tabs Home/Journal/Tasks).
Die **Spike-Werkbank** ist per **Long-Press auf das Header-Badge** in `home_screen.dart`
erreichbar (Dev-Eingang — kann später raus).

## 4. Was fehlt (= Phase-1-Arbeit)

Drei `data/`-Services sind bewusste **Stubs** (`throw UnimplementedError`,
`isAvailable() => false`) und müssen implementiert werden — die lauffähige Logik
liegt jeweils im zugehörigen Spike:

| Service-Stub | Referenz-Implementierung | Kernlogik |
|---|---|---|
| `data/transcription/sherpa_transcription_service.dart` | `spikes/spike1_stt.dart` | sherpa Whisper **base**: Modell laden/entpacken → `OfflineRecognizer` → Text |
| `data/cleanup/gemma_cleanup_service.dart` | `spikes/spike2_llm.dart` | Qwen 1.5B via flutter_gemma → JSON `{cleaned, summary, segments}` (eine Aufnahme = ein Paket, NICHT pro Satz). Prompt in `kCleanupPromptTemplate` |
| `data/classifier/embedding_classifier.dart` | `spikes/spike3_embed.dart` | e5-small/ONNX → Mean-Pool → L2 → Cosine. `warmUp()` bettet `Category.description` als Prototypen ein |

Dazu: **UI an die Pipeline verdrahten** (Capture-Flow → `pipelineProvider.run(...)`,
Journal-Timeline aus `repository.watchJournalEntries(...)` (**eine Karte pro
Aufnahme**), Kategorie-Korrektur über `repository.updateStatementCategory(...)`).

> **Stand (2026-06-27):** Aufgaben 1–7 umgesetzt; Datenmodell ist
> **recording-zentriert** (eine Aufnahme = ein Eintrag-Paket: `cleaned_text` +
> `summary` auf dem Recording, Statements nur als Kategorie-Marks). UX-Referenz:
> [`Stimme.dc.html`](../../Stimme.dc.html). Geräte-Floor: Android 12+ (Z Fold 2 / SM-F916B).

---

## 5. Aufgaben in Reihenfolge (vertikaler Slice)

1. **Classifier zuerst** (am wenigsten Risiko, schon auf Gerät bewiesen):
   `EmbeddingClassifier` aus `spike3_embed.dart` herausziehen.
   `warmUp(categories)` baut Prototyp-Vektoren aus `category.description`
   (`passage: …`), `classify()` bettet die Aussage ein (`query: …`), Cosine,
   `confidence = Gap Top-1↔Top-2`. ONNX-Init nur **einmal** (`OrtEnv.instance.init()`).
2. **CleanupService:** Logik aus `spike2_llm.dart`. **Pro Anfrage frische
   Session** (sonst Bias), JSON-Markdown defensiv entpacken.
3. **TranscriptionService:** Logik aus `spike1_stt.dart`. Modell-Download/Entpacken
   + `OfflineRecognizer`.
4. **Modell-Bootstrapping zentralisieren:** Download/Cache der drei Modelle an
   einen Ort (App-Support-Dir), mit Fortschritt + „schon vorhanden"-Check.
   Idealerweise ein Onboarding-/Ladescreen beim ersten Start.
5. **Capture-Flow verdrahten:** Aufnahme (`record`-Paket, Mikro-Permission) →
   `RecordingScreen` → `audioPath` → `pipelineProvider.run(audioPath, userId:'local', categories)`.
   Pipeline-Events (`PipelineStage`/`PipelineStatementReady`/`PipelineError`/`PipelineDone`)
   live im `ProcessingScreen`/`ResultScreen` anzeigen.
6. **Kategorien seeden:** beim ersten Start `repository.seedDefaultCategories('local')`.
7. **Journal-Timeline:** `repository.watchJournalEntries()` → **eine Karte pro
   Aufnahme** (nicht pro Satz), mit mehreren Kategorie-Punkten (Farbe aus
   `Category.colorValue`). Ergebnis-/Detailansicht: 3 Tabs Zusammenfassung /
   Bereinigt / Roh wie in [`Stimme.dc.html`](../../Stimme.dc.html).
8. **Korrektur-UX:** niedrige Confidence (`< JournalPipeline.lowConfidenceThreshold`)
   markieren → Nutzer kann Kategorie ändern (`updateStatementCategory(..., userConfirmed: true)`).
9. **Rohtranskript** pro Recording per Toggle einsehbar (Faithfulness).

---

## 6. Kritische Stolperfallen (sparen Stunden)

- **`libonnxruntime.so` ist heikel.** sherpa **und** das onnxruntime-Paket bündeln
  je eine — mit **inkompatiblen versionierten Symbolen** (`OrtGetApiBase@VERS_1.24.3`
  vs `@1.15.1`). Gelöst, indem sherpas 1.24.3-Lib in
  `android/app/src/main/jniLibs/arm64-v8a/` liegt (gewinnt den Merge) +
  `pickFirst` in `android/app/build.gradle.kts`. **Beim Hinzufügen weiterer ABIs
  (armeabi-v7a, x86_64) die sherpa-Lib dort ebenfalls hinkopieren**, sonst crasht
  STT beim Start. Details: [Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md).
- **Nicht zu EmbeddingGemma/LiteRT zurück.** Dessen `libLiteRtLm.so` braucht
  Android 12+ (minSdk 31, `_Unwind_Resume@LIBC_R`) → crasht auf dem S9. Mehr
  Embedding-Qualität bei Bedarf über **größeres e5 (base/large) als ONNX** holen
  (kein Geräte-Floor), nicht über EmbeddingGemma.
- **flutter_gemma-Session-Bias:** Sessions akkumulieren den Verlauf. Für jede
  Cleanup-Anfrage eine **neue** Session.
- **compileSdk-Override:** `android/build.gradle.kts` hebt Subprojekte < 34 auf 36
  (das onnxruntime-Plugin kompiliert sonst gegen 33 < AndroidX-Bedarf). Nicht entfernen.
- **Modell-Downloads:** e5 (intfloat) und Qwen (litert-community) sind **ungated,
  kein Token**. Modelle sind groß → nicht ins APK packen, zur Laufzeit laden.
- **„App öffnet sich nicht"** war zweimal in Wahrheit ein nativer Start-Crash in
  `main()` — immer per `adb logcat` prüfen, nicht raten.

---

## 7. Harte Architektur-Regeln (tragend)

Voll in [CLAUDE.md](../../CLAUDE.md); die wichtigsten beim Coden:
- **Nur on-device**, nie unverschlüsselt speichern (SQLCipher immer an).
- **KI ordnet nur** — Cleanup säubert/segmentiert, Embeddings klassifizieren;
  keine Interpretation, keine Meinungen, kein Raten.
- **Interfaces abstrakt** (`domain/services/`), Implementierungen in `data/` —
  Features nie direkt gegen Implementierungen verdrahten (geht über die Provider).
- **Rohtranskript zuerst speichern**, vor LLM/Classifier. Macht die Pipeline schon.
- **Fail per Stufe:** Fehler in Cleanup/Classify darf das gesicherte Transkript
  nicht verlieren. Macht die Pipeline schon.
- **Sync-fähig:** UUID-PK (PowerSync verwaltet `id` automatisch), `updated_at` +
  `user_id` überall (Phase-1-Default `'local'`). **Kein `db.connect()`.**

---

## 8. Verifizieren (Pflicht vor „fertig")

1. `flutter analyze` sauber.
2. **Auf dem S9 fahren:** build → install → echten Flow durchspielen (reden →
   Timeline). Bei nativen Themen `adb logcat` mitlesen.
3. Bestätigen: Rohtranskript bleibt bei Cleanup-/Classify-Fehler erhalten;
   Kategorie-Korrektur persistiert; nach App-Neustart sind Daten da (verschlüsselt).

---

## 9. Doku-Landkarte

- [CLAUDE.md](../../CLAUDE.md) — Tech-Stack, harte Regeln, Phasenplan (auto-geladen)
- [docs/Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md) — **warum** der Stack so ist (e5-Pivot, native libs, Qualität vs. Geräte)
- [docs/Implementierung_Phase0-1_Lokaler-MVP.md](Implementierung_Phase0-1_Lokaler-MVP.md) — Leitfaden mit Datenmodell, Pipeline-Code, UI-Screens, Teil 7 (Sortierung)
- [docs/konzept/Konzept_KI-Sprachtagebuch_Plan.md](../konzept/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Datenschutz, Kategorien
- [README.md](../../README.md) — Überblick + Schnellstart

---

## 10. Vorgeschlagener Eröffnungs-Prompt für die neue Session

> „Wir starten Phase 1 von Disponere (lokaler MVP). Lies CLAUDE.md,
> docs/Uebergabe_Phase1.md und docs/Spike-Ergebnisse_Phase0.md. Beginne mit
> Aufgabe 1 aus dem Übergabeprotokoll: den `EmbeddingClassifier` (data/classifier/)
> auf Basis der Referenz in features/spikes/spike3_embed.dart implementieren.
> Denk erst über den Ansatz nach, bevor du endgültig umsetzt, und verifiziere am
> Ende auf dem Galaxy S9."

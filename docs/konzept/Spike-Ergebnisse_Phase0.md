# Spike-Ergebnisse & Entscheidungsprotokoll — Phase 0

Dieses Dokument hält fest, **was die vier Modell-Spikes ergeben haben** und
**warum** die jeweiligen Technik-Entscheidungen so getroffen wurden — inklusive
der nicht offensichtlichen Sackgassen. Wer verstehen will, warum der Code so
aussieht, wie er aussieht, liest das hier.

Referenzgerät aller Messungen: **Samsung Galaxy S9 (SM-G960F, Exynos 9810,
Android 10 / API 29)** — bewusst ein schwaches, älteres Gerät.

Die ausführbaren Spikes lebten in `lib/features/spikes/` und dienten Phase 1 als
Referenz-Implementierung; **entfernt 2026-07-15** (Store-Prep-Aufräumen, versteckter
Dev-Zugang in `home_screen` mit ausgebaut) — die verifizierte Referenz sind jetzt die
realen Implementierungen `lib/data/classifier/embedding_classifier.dart` und
`lib/data/transcription/sherpa_transcription_service.dart`.

> **Update (2026-06-27) — was sich seit Phase 0 geändert hat:** Der Geräte-Floor
> wurde auf **Android 12+** angehoben (der S9 war der De-Risk-Boden, nicht das
> Markt-Minimum). Damit skalieren die Modelle hoch: Whisper statt tiny,
> **Qwen 2.5 1.5B** statt 0.5B. Eine Aufnahme bleibt **ein Eintrag-Paket**
> (Fließtext + Stichpunkte), die Segmente sind nur Klassifikations-Input.
>
> **Update (2026-07-03) — Phase-1-Härtung am echten Gerät (Z Fold 2):**
> STT jetzt **Whisper small** (base war zu ungenau). Classifier **e5-base** statt
> e5-small (small zu schwach; e5-large gemessen schlechter), **Neutral-Marge 0.004**
> (Geräte-Sweep: 87,5 % Treffer / 100 % Neutral-Ablehnung). Die **Summary erzeugt
> NICHT das LLM**, sondern die Pipeline **extraktiv** aus den eingeordneten Sätzen
> (Qwen 1.5B halluziniert Stichpunkte). Schrift **lokal gebündelt** (kein
> google_fonts/Netz). Cleanup-Prompt **strikt wörtlich** (gegen Faktverzerrung).
> Lebender Stand: [STATUS.md](../STATUS.md).
>
> Die folgenden Spike-Ergebnisse sind die **historische Momentaufnahme auf dem S9**;
> sie bleiben als Begründung erhalten.

---

## Spike 1 — STT (Sprache → Text) ✅

- **Frage:** Reicht on-device-STT in Qualität und Tempo?
- **Entscheidung:** **sherpa_onnx mit Whisper tiny.** Cross-Platform, läuft über
  `libonnxruntime.so`.
- **Ergebnis:** ~4.5 s für eine kurze Aufnahme auf dem S9. Brauchbar.
- **Hinweis:** Modell wird beim ersten Start heruntergeladen/entpackt (zu groß
  fürs APK). Auf iOS/macOS später optional flutter_whisper_kit hinter demselben
  Interface.

## Spike 2 — Cleanup & Segmentierung ✅

- **Frage:** Kann ein kleines on-device-LLM Rohtranskripte säubern und in
  einzelne Aussagen zerlegen — ohne zu interpretieren?
- **Entscheidung:** **Qwen 2.5 0.5B Instruct über flutter_gemma** (MediaPipe-Engine).
  Quelle `litert-community/Qwen2.5-0.5B-Instruct` (`.task`, ~500 MB, kein Token).
- **Ergebnis:** Liefert valides JSON `{"statements": [...]}`.
- **Gelernt (im Code berücksichtigt):**
  - JSON defensiv parsen — das Modell wickelt es manchmal in einen
    Markdown-Codeblock; den vor `jsonDecode` entfernen.
  - Pro Anfrage eine **frische Session** verwenden. flutter_gemma-Sessions
    akkumulieren den Gesprächsverlauf → sonst Bias.

## Spike 3 — Sortierung (Klassifikation) ✅ — mit Modell-Pivot

- **Frage:** Reichen **Embeddings** für die Kategoriezuordnung?
- **Architektur-Vorgabe (CLAUDE.md):** *„Embeddings klassifizieren."* Also **nicht**
  das LLM per Prompt entscheiden lassen, sondern: Kategorie-Beschreibung einbetten
  → Prototyp-Vektor, Aussage einbetten, höchste **Cosine-Ähnlichkeit** = Kategorie,
  **Confidence = Gap Top-1↔Top-2**.

### Warum nicht LLM-Klassifikation?
Ein erster Versuch ließ Qwen per Prompt klassifizieren. Das scheiterte
reproduzierbar an drei Symptomen — alle Folge des falschen Werkzeugs:
Konversations-Bias (Session akkumuliert → alles wird „Beruf & Arbeit"),
MediaPipe-Crash beim 2. `createSession()`, Context-Overflow nach wenigen Anfragen.
**Embeddings haben keines dieser Probleme** (deterministisch, pro Text unabhängig,
kein Session-Zustand).

### Modell-Pivot: EmbeddingGemma → multilingual-e5-small
1. **Zuerst gewählt:** EmbeddingGemma 300M über `flutter_gemma_embeddings`
   (LiteRT). Build kompilierte sauber, aber die App **crasht beim Laden des
   Embedding-Runtimes auf dem S9**:
   ```
   dlopen failed: cannot locate symbol "_Unwind_Resume@LIBC_R"
   referenced by ".../libLiteRtLm.so"
   ```
   **Ursache** (aus `.note.android.ident` der `.so`): das Prebuilt ist mit
   **minSdk 31 (Android 12)** gebaut und referenziert ein versioniertes
   libc-Symbol, das es erst ab Android 12 gibt. Das ist ein **harter OS-Floor**,
   app-seitig nicht reparierbar. Der S9 (Android 10) fällt damit raus.
   *Korrekte URL am Rande:* `google/embeddinggemma-300m-8bit` existiert nicht;
   die echten on-device-`.tflite` liegen unter `litert-community/embeddinggemma-300m`.
2. **Pivot (Entscheidung):** **intfloat/multilingual-e5-small (ONNX int8)** über
   das `onnxruntime`-Paket.
   - MIT-Lizenz, **kein Token/gated**, mehrsprachig inkl. Deutsch, 384 Dim, ~118 MB.
   - `libonnxruntime.so` läuft via sherpa bereits auf allen Zielgeräten — **kein
     API-Floor**, auch Android 10.
   - Tokenizer: `dart_sentencepiece_tokenizer` lädt das HF-`tokenizer.json`
     (XLM-R) direkt.

### Pipeline (siehe `spike3_embed.dart`)
Download (ungated) → `tokenizer.json` laden → `encode` → ONNX-Inferenz
(`input_ids`/`attention_mask` als Int64) → `last_hidden_state` →
**Mean-Pooling mit Maske** → **L2-Norm** → Cosine (= Dot bei normalisierten
Vektoren). e5-Präfixe: Aussage = `query: …`, Kategorie = `passage: …`.

### Ergebnis auf S9
- **6/10 roh**, aber **~29 ms pro Embedding** (492 ms für 17 Einbettungen).
- **Alle Fehlklassifikationen** hatten ein **niedriges Δ (≤ 0.014)** → das
  Confidence-Gating markiert jede Unsicherheit. Genau der „nachfragen"-Mechanismus
  aus dem Konzept.
- **Bewertung:** Spike bestanden. Embeddings sind on-device tragfähig, schnell und
  liefern eine verlässliche Unsicherheit. Die Roh-Genauigkeit ist ein
  **Beschreibungs-Thema** (Prototyp-Texte), kein Architektur-Problem — in Phase 1
  mit besseren `Category.description` und 30–50 gelabelten Beispielen heben
  (nicht auf die 10 Testfälle überanpassen).

### Qualität vs. Geräteabdeckung — verlieren neuere Geräte etwas?
Nein. Zwei getrennte Achsen:
- **Performance:** e5/ONNX läuft auf jedem Gerät identisch; das S9 ist nur der
  Worst-Case-Boden (~29 ms). Neuere Geräte sind schneller — **kein Nachteil**.
- **Qualität:** hängt am Modell, nicht am Gerät. Ein e5-Embedding ist auf einem
  Flaggschiff bit-genau dasselbe wie auf dem S9 — kein „altes Gerät zieht runter".

EmbeddingGemma 300M liegt auf Benchmarks *etwas* über e5-small, ist für 7 grobe
Kategorien aber kaum relevant (die Spike-Fehler waren Beschreibungs-, kein
Modell-Limit). Falls später mehr Genauigkeit nötig ist, ist der saubere Hebel ein
**größeres e5 (base/large) als ONNX** — läuft weiter auf *allen* Geräten, kein
API-Floor. EmbeddingGemma nur als optionales „besser auf Android 12+"
(`isAvailable()`-Muster) erwägen, wenn der Mehrwert mit echten Daten belegt ist.

## Spike 4 — Geräte-Matrix ✅

- **Frage:** Trägt ein schwaches Gerät die ganze Kette (RAM, Thermik, Stabilität)?
- **Ergebnis:** STT + LLM-Cleanup + Embedding laufen **alle auf dem S9 (Android 10)**.
  Genau die Geräteklasse, die EmbeddingGemma/LiteRT ausgeschlossen hätte — der
  e5/ONNX-Pivot war für die Geräteabdeckung entscheidend.

---

## Native Stolperfalle: zwei `libonnxruntime.so`

Mit `onnxruntime` **und** `sherpa_onnx` bündeln zwei Pakete je eine
`libonnxruntime.so`. Beim Mergen entsteht ein Konflikt — und beide brauchen
**unterschiedliche, versionierte** Symbole:

| Lib | exportiert |
|---|---|
| onnxruntime-Paket | `OrtGetApiBase@@VERS_1.15.1` |
| sherpa | `OrtGetApiBase@@VERS_1.24.3` |

sherpas `libsherpa-onnx-c-api.so` hat eine **harte, versionierte** Abhängigkeit auf
`@VERS_1.24.3`. Behält der Merge die 1.15.1-Lib, findet sherpa sein Symbol nicht →
Absturz in `main()` bei `sherpa.initBindings()`.

**Lösung (umgesetzt):** sherpas **1.24.3**-`libonnxruntime.so` liegt in
[`android/app/src/main/jniLibs/arm64-v8a/`](../../android/app/src/main/jniLibs/) —
App-`jniLibs` gewinnen den Merge. Zusätzlich in
[`android/app/build.gradle.kts`](../../android/app/build.gradle.kts):
`packaging { jniLibs.pickFirsts.add("**/libonnxruntime.so") }`.
Das **onnxruntime-Paket** nutzt diese 1.24.3-Lib problemlos mit, weil es
`OrtGetApiBase` per Namen (`dlsym`) sucht und ORT abwärtskompatibel ist.

Außerdem: das `onnxruntime`-Plugin kompiliert gegen SDK 33, seine AndroidX-Deps
verlangen aber ≥ 34. Deshalb in [`android/build.gradle.kts`](../../android/build.gradle.kts)
ein `subprojects`-Hook, der Android-Library-Subprojekte unter 34 auf compileSdk 36
anhebt.

> **Beim Hinzufügen neuer ABIs** (armeabi-v7a, x86_64) die passende sherpa-
> `libonnxruntime.so` ebenfalls in `jniLibs/<abi>/` ablegen, damit dort dieselbe
> Version gewinnt.

---

## Konsequenzen für Phase 1

- **Classifier:** `EmbeddingClassifier` mit e5-small/ONNX umsetzen (Referenz:
  `spike3_embed.dart`). EmbeddingGemma/LiteRT erst wieder erwägen, wenn das
  Mindest-Android ≥ 12 ist.
- **Confidence-Schwelle:** `JournalPipeline.lowConfidenceThreshold` (0.05) gegen
  einen größeren gelabelten Satz feinkalibrieren.
- **Kategorie-Beschreibungen** sind klassifikationsrelevant — sie speisen die
  Prototyp-Vektoren. Qualität hier zahlt direkt auf die Trefferquote ein.

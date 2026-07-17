# Implementierungs-Leitfaden — Phase 0 & 1 (Lokaler MVP)

> **Scope dieses Dokuments:** Vollständig und detailliert für **Phase 0** (Arbeitsumgebung + Spikes) und **Phase 1** (lokaler MVP auf *einem* Gerät, vollständig offline und verschlüsselt). Am Ende läuft die komplette Kette **reden → transkribieren → bereinigen → sortieren → farbige Timeline** auf deinem Gerät.
> **Bewusst nicht hier:** Sync, Multi-Device, E2EE-über-Netz, Accounts, Billing → das ist Phase 2/3 und bekommt einen eigenen Leitfaden. Das Fundament hier ist aber **sync-fähig** angelegt, damit Phase 2 additiv bleibt.
>
> **Wichtiger Hinweis zu Code-Beispielen:** Die Snippets zeigen Struktur und Idiom. Exakte API-Signaturen der Pakete (`sherpa_onnx`, `flutter_gemma`, `flutter_local_ai`, `powersync`) bitte gegen das jeweilige README/pub.dev prüfen — die Versionen bewegen sich monatlich. Wo du eine Version siehst, nimm die neueste stabile.
>
> **Aktualisierung (2026-07-03) — umgesetzte Werte weichen von diesem Leitfaden ab:**
> STT **Whisper small** (nicht base/tiny), Embeddings **e5-base** (nicht e5-small;
> small zu schwach, large gemessen schlechter), **Neutral-Marge 0.004** (Geräte-Sweep).
> Die **Summary erzeugt die Pipeline extraktiv** aus den eingeordneten Sätzen — das LLM
> liefert nur `cleaned` (Qwen 1.5B halluziniert Stichpunkte). Schrift **lokal gebündelt**
> (kein google_fonts). Aktuelle Versionen: `record ^7.1.0`, `sherpa_onnx ^1.10.30`.
> Lebender Stand: [STATUS.md](../STATUS.md) · [../CLAUDE.md](../../CLAUDE.md).

---

## Inhaltsübersicht

- **Teil 0** — Arbeitsumgebung einrichten
- **Teil 1** — Spikes zuerst (Modellwahl de-risken)
- **Teil 2** — Projekt anlegen & Architektur-Grundgerüst
- **Teil 3** — Datenmodell (sync-fähig)
- **Teil 4** — Verschlüsselte lokale Datenbank
- **Teil 5** — Stufe 1 + 2: Aufnahme & Transkription
- **Teil 6** — Stufe 3: Cleanup & Segmentierung (kleines LLM)
- **Teil 7** — Stufe 4: Sortierung (Embeddings)
- **Teil 8** — Pipeline-Orchestrierung
- **Teil 9** — UI (das Transparenz-Kernfeature)
- **Teil 10** — Tests & Qualitätssicherung
- **Teil 11** — Definition of Done & Übergang zu Phase 2

---

## Teil 0 — Arbeitsumgebung einrichten

**Ziel:** Eine lauffähige Flutter-Entwicklungsumgebung für mindestens eine Zielplattform (Empfehlung: zuerst Desktop oder Android, weil schneller iterierbar als iOS).

1. **Flutter SDK installieren.** Von flutter.dev die SDK holen, `PATH` setzen.
2. **Toolchains:**
   - Android: Android Studio + Android SDK + ein Emulator oder echtes Gerät.
   - iOS (nur auf macOS): Xcode + CocoaPods.
   - Desktop: je nach OS (Windows: Visual Studio Build Tools; macOS: Xcode; Linux: clang/GTK).
3. **Prüfen:**
   ```bash
   flutter doctor -v
   ```
   Alle Häkchen für deine Zielplattform müssen grün sein.
4. **IDE:** VS Code (mit Flutter-Extension) oder Android Studio.
5. **Desktop aktivieren** (falls du auf dem PC startest):
   ```bash
   flutter config --enable-windows-desktop   # bzw. macos / linux
   ```

**Empfehlung für Phase 1:** Entwickle und teste zuerst auf **einem echten Mittelklasse-Android oder dem Desktop**. Ein echtes Handy ist wichtig, weil On-Device-Performance der Kern-Kipppunkt ist (siehe Spikes).

---

## Teil 1 — Spikes zuerst (Modellwahl de-risken)

**Bevor du das richtige Projekt baust:** drei kleine Wegwerf-Prototypen, um die offenen Modell-Entscheidungen zu klären. Jeweils ein minimales `flutter create`-Wegwerfprojekt reicht. Ergebnis = drei festgelegte Entscheidungen, die du dann in Phase 1 einbaust.

### Spike 1 — Deutsch-Transkription
- **Frage:** Welches STT-Modell transkribiert freies, vernuscheltes Deutsch brauchbar — und wie schnell auf einem echten Handy?
- **Test:** `sherpa_onnx` (cross-platform, ggf. deutsch-fine-tuned Modell, z. B. `whisper-small.de`) gegen `flutter_whisper_kit` (iOS/macOS, Apple WhisperKit). Sprich 3–4 echte, unstrukturierte Monologe ein (mit „ähm", Fehlstarts).
- **Messen:** grobe Wortfehlerrate (Transkript vs. das, was du gesagt hast), Latenz pro Minute Audio, Akku/Hitze.
- **Entscheidung:** Modellgröße festlegen. `sherpa_onnx` als Primär-Implementierung (alle Plattformen); `flutter_whisper_kit` als optionaler iOS/macOS-Pfad hinter demselben `TranscriptionService`-Interface. Faustregel: lieber `small` mit ordentlichem Deutsch als `tiny` mit Matsch.

### Spike 2 — Cleanup + Segmentierung
- **Frage:** Kann ein kleines LLM den Rohtext bereinigen und in Aussagen zerlegen, **ohne** den Sinn zu verändern (Prinzip „nicht interpretieren")?
- **Test:** Das Cleanup-Prompt (siehe Teil 6) auf (a) `flutter_local_ai` (Gemini Nano / Apple Foundation Models) und (b) einem gebündelten Kleinmodell via `flutter_gemma` (z. B. Gemma 3 1B oder Qwen3 0.6B).
- **Messen:** Bleibt der Wortlaut treu? Wird sinnvoll und nicht zu fein/grob segmentiert? Wird nichts erfunden oder weggelassen?
- **Entscheidung:** Cleanup-Modell (und ob native OS-KI als Primärweg taugt).
- **Bekannte Einschränkungen:** `flutter_local_ai` unterstützt auf Windows (AI Foundry) keinen strukturierten JSON-Output — der Cleanup-Prompt fällt auf Windows *immer* auf `flutter_gemma` zurück. Auf Android: Gemini Nano ist auf entsperrtem Bootloader (Entwickler-Gerät) nicht verfügbar — Spike zwingend auf Consumer-Android testen.

### Spike 3 — Sortierung ✅
- **Frage:** Reichen Embeddings für die Kategoriezuordnung?
- **Test:** ~30–50 von Hand gelabelte deutsche Beispielaussagen. `multilingual-e5-small` (Zero-Shot via Kategorie-Beschreibungen). Cosine-Ähnlichkeit → Top-Kategorie.
- **Messen:** Trefferquote; wie oft sind Top-1 und Top-2 knapp (→ diese Fälle gehen später an den Nutzer).
- **Entscheidung (getroffen):** **intfloat/multilingual-e5-small (ONNX int8)** über das `onnxruntime`-Paket — **nicht** EmbeddingGemma (dessen LiteRT-Prebuilt braucht Android 12+). Confidence-Schwelle 0.05 für „nachfragen".
- **Ergebnis auf S9 (Android 10):** 6/10 roh, ~29 ms/Embedding, **alle Fehler durch niedriges Δ markiert**. Spike bestanden; Roh-Genauigkeit in Phase 1 über bessere Kategorie-Beschreibungen heben. Begründung + native `libonnxruntime.so`-Auflösung: [Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md).

### Spike 4 — Geräte-Matrix & RAM-Budget
- **Frage:** Wie viel RAM und Latenz braucht die komplette Pipeline auf dem schwächsten Zielgerät?
- **Test:** Komplette Pipeline (Transkription + Cleanup + Embedding) auf (a) schwachem Android (3 GB RAM, Mittelklasse 2021–22), (b) mittlerem iPhone, (c) Desktop. Messen: Peak-RAM während Inferenz, End-to-End-Latenz (Aufnahme-Ende bis erste Timeline-Karte sichtbar), Gerätewärme nach 3 Durchläufen.
- **Entscheidung:** Mindest-Gerätespezifikation + welcher Modus (OS-Modell vs. gebündelt) auf welchem Segment greift.

> **Ergebnis von Teil 1:** vier festgelegte Modelle/Tools + Mindest-Gerätespezifikation. Die trägst du in Phase 1 ein. Die Wegwerfprojekte kannst du löschen.

---

## Teil 2 — Projekt anlegen & Architektur-Grundgerüst

```bash
flutter create --org com.deinname tagebuch_app
cd tagebuch_app
git init && git add -A && git commit -m "init"
```

### Ordnerstruktur (feature-orientiert, mit klaren Schichten)

```
lib/
  main.dart
  app.dart                      # App-Wurzel, Theme, Routing
  core/
    db/                         # DB-Setup, Schema, Verschlüsselung
    di/                         # Provider-Registrierung (Riverpod)
    result.dart                 # Result/Either-Typ für Fehlerbehandlung
  domain/
    models/                     # Recording, Statement, Category ...
    services/                   # ABSTRAKTE Interfaces (austauschbar!)
      transcription_service.dart
      cleanup_service.dart
      classifier.dart
      journal_repository.dart
  data/
    transcription/              # sherpa_onnx (+ flutter_whisper_kit iOS/macOS)
    cleanup/                    # flutter_local_ai + flutter_gemma
    classifier/                 # Embedding-Klassifikator
    repository/                 # PowerSync/SQLite-Implementierung
  features/
    capture/                    # Aufnahme-Screen + Pipeline-Trigger
    timeline/                   # farbige Timeline
    statement_detail/           # Detail + Original-Toggle + Korrektur
    categories/                 # Kategorienverwaltung
    setup/                      # Passphrase/Onboarding
  pipeline/
    pipeline.dart               # Orchestrierung der Stufen 1–4
```

### Warum Interfaces *jetzt*

Die vier `domain/services`-Interfaces sind das Herzstück der Erweiterbarkeit:
- **`TranscriptionService`**, **`CleanupService`**, **`Classifier`** sind austauschbar → du kannst native OS-KI gegen gebündelte Modelle tauschen, ohne den Rest anzufassen.
- **`JournalRepository`** kapselt den Speicher → in Phase 2 schaltest du dahinter Sync ein, ohne die UI zu ändern.

### State Management

**Riverpod** (`flutter_riverpod`). Gründe: testbar, kein Boilerplate-Inferno, gut für asynchrone Streams (die du für die Live-Sortier-Anzeige brauchst).

### `pubspec.yaml` (Phase 1, lokal-only)

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.5.1        # State Management

  # Lokale DB mit eingebauter SQLCipher-Verschlüsselung.
  # In Phase 1 NUR offline genutzt (kein Sync verbunden) — Phase 2 = additiv.
  powersync: ^2.0.0              # enthält EncryptionOptions/SQLCipher
  flutter_secure_storage: ^9.2.2 # für den verpackten DB-Schlüssel

  record: ^7.1.0                 # Audioaufnahme
  permission_handler: ^11.3.1    # Mikrofon-Berechtigung

  sherpa_onnx: ^1.10.30          # On-Device-STT (Whisper small) — bündelt libonnxruntime.so
  # flutter_whisper_kit: ^LATEST # iOS/macOS optional hinter TranscriptionService
  flutter_gemma: ^1.1.1          # Cleanup-LLM (Qwen 2.5 1.5B)
  flutter_gemma_mediapipe: ^1.0.2

  onnxruntime: ^1.4.1            # Embedding-Inferenz (e5-base, Spike 3)
  dart_sentencepiece_tokenizer: ^1.3.2  # XLM-R tokenizer.json für e5

  uuid: ^4.4.0
  path_provider: ^2.1.4
  collection: ^1.18.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0
```

> **Hinweis Spike 3:** Klassifikation läuft über `onnxruntime` (e5-small), nicht
> über `flutter_gemma_embeddings`/EmbeddingGemma — dessen LiteRT-Prebuilt verlangt
> Android 12+. Zur Koexistenz von sherpa- und onnxruntime-`libonnxruntime.so` siehe
> [Spike-Ergebnisse_Phase0.md](../konzept/Spike-Ergebnisse_Phase0.md). Die ursprünglich
> geplante `flutter_local_ai`-Primärschiene wurde in Spike 2 zugunsten von
> `flutter_gemma`/Qwen zurückgestellt.

---

## Teil 3 — Datenmodell (sync-fähig von Tag 1)

**Designregeln, die Phase 2 billig machen:**
- **UUID v4** als Primärschlüssel (keine Auto-Increment-IDs — die brechen beim Sync).
- **`updated_at`** überall (für spätere Konfliktauflösung).
- **`user_id`** schon vorhanden, in Phase 1 mit einem festen lokalen Default belegt.
- **Verschlüsselungsgrenze klar:** Inhalts-Felder (Transkript, Aussagetext) sind die sensiblen Daten. In Phase 1 schützt sie die DB-Verschlüsselung (Teil 4); in Phase 2 kommt zusätzlich Feld-Verschlüsselung vor dem Sync.

### Entitäten

```dart
// domain/models/recording.dart
class Recording {
  final String id;            // UUID
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? audioPath;    // optional; siehe Audio-Aufbewahrung
  final String rawTranscript; // Stufe 2 — IMMER behalten (Transparenz)
  final ProcessingStatus status;
}

// domain/models/statement.dart  (ein segmentierter, sortierter Satz)
class Statement {
  final String id;            // UUID
  final String recordingId;   // FK
  final String userId;
  final String text;          // bereinigte Einzelaussage (Stufe 3)
  final String categoryId;    // zugeordnete Kategorie (Stufe 4)
  final double confidence;    // Abstand Top-1 zu Top-2
  final bool userConfirmed;   // vom Nutzer bestätigt/korrigiert?
  final int orderIndex;       // Reihenfolge innerhalb der Aufnahme
  final DateTime createdAt;
  final DateTime updatedAt;
}

// domain/models/category.dart
class Category {
  final String id;            // UUID
  final String userId;
  final String name;          // "Mentale Gesundheit"
  final int colorValue;       // ARGB-Int (rosa, blau, ...)
  final String description;   // für Zero-Shot-Embedding der Kategorie
  final int sortOrder;
}
```

### SQL-Schema (wird über die DB-Schicht angelegt)

```sql
CREATE TABLE categories (
  id TEXT PRIMARY KEY, user_id TEXT, name TEXT, color_value INTEGER,
  description TEXT, sort_order INTEGER, updated_at TEXT
);
CREATE TABLE recordings (
  id TEXT PRIMARY KEY, user_id TEXT, created_at TEXT, updated_at TEXT,
  audio_path TEXT, raw_transcript TEXT,
  cleaned_text TEXT,           -- zusammenhängender Fließtext (das Eintrags-Paket)
  summary TEXT,                -- JSON: [{"text":"…","categoryId":"…"}] (Stichpunkte)
  status TEXT
);
-- statements = Kategorie-MARKS (klassifizierte Phrasen EINER Aufnahme), KEINE
-- eigenständigen Notizen: text = Phrase aus cleaned_text, plus Kategorie/Confidence.
CREATE TABLE statements (
  id TEXT PRIMARY KEY, recording_id TEXT, user_id TEXT, text TEXT,
  category_id TEXT, confidence REAL, user_confirmed INTEGER,
  order_index INTEGER, created_at TEXT, updated_at TEXT
);
CREATE INDEX idx_statements_recording ON statements(recording_id);
CREATE INDEX idx_statements_category ON statements(category_id);
```

---

## Teil 4 — Verschlüsselte lokale Datenbank

**Strategie:** PowerSync von Anfang an verwenden, aber **offline** (nicht mit einem Backend verbunden). PowerSync läuft vollständig offline; Sync wird in Phase 2 einfach „angeschaltet". Die lokale Datei ist mit **SQLCipher (AES-256)** verschlüsselt.

### Schlüssel-Ableitung (Phase 1)

- Die App generiert beim ersten Start einen **zufälligen 32-Byte-DB-Schlüssel** und legt ihn direkt in `flutter_secure_storage` (Keychain/Keystore) ab — kein Passphrasen-Dialog, kein Recovery-Key.
- **Argon2id ist Phase 2:** Erst wenn Sync und E2EE hinzukommen, wird aus einer Nutzer-Passphrase ein Schlüssel via Argon2id abgeleitet. Erst dann wird auch der Recovery-Key-Flow benötigt.
- **Beim Onboarding klar kommunizieren:** „Gerät verloren ohne Backup = Daten weg." In Phase 1 gibt es keinen Wiederherstellungsweg — das ist explizit so.
- **Nichts** im Klartext speichern.

```dart
// core/db/database.dart  (repräsentativ — API gegen powersync-README prüfen)
final schema = Schema([
  Table('categories', [/* Columns ... */]),
  Table('recordings', [/* Columns ... */]),
  Table('statements', [/* Columns ... */]),
]);

Future<PowerSyncDatabase> openEncryptedDb(String sqlcipherKey) async {
  final dir = await getApplicationDocumentsDirectory();
  final path = p.join(dir.path, 'tagebuch.db');
  // PowerSync v2: EncryptionOptions im Haupt-Package (kein powersync_sqlcipher mehr).
  final db = PowerSyncDatabase(
    schema: schema,
    path: path,
    encryptionOptions: EncryptionOptions(encryptionKey: sqlcipherKey),
  );
  await db.initialize();
  // KEIN db.connect(...) in Phase 1 — bewusst offline.
  return db;
}
```

> Beim Setup-Screen (Teil 9) führst du die Passphrase-Erstellung und Schlüsselableitung durch, bevor die DB geöffnet wird.

---

## Teil 5 — Stufe 1 + 2: Aufnahme & Transkription

### Mikrofon-Berechtigung
```dart
final status = await Permission.microphone.request();
if (!status.isGranted) { /* UI-Hinweis */ }
```
Plattform-Manifeste/Plists nicht vergessen (Android `RECORD_AUDIO`, iOS `NSMicrophoneUsageDescription`, Desktop entsprechend).

### Aufnahme (`record`)
```dart
final recorder = AudioRecorder();
await recorder.start(const RecordConfig(encoder: AudioEncoder.wav), path: tmpPath);
// ... Nutzer redet ...
final filePath = await recorder.stop();
```
WAV ist für Whisper am unkompliziertesten. Für die Live-„hört zu"-Anzeige kannst du den Amplituden-Stream des `record`-Pakets nutzen.

### Transkription (`sherpa_onnx`)
```dart
// data/transcription/sherpa_transcription_service.dart
class SherpaTranscriptionService implements TranscriptionService {
  @override
  Future<String> transcribe(String audioPath) async {
    // Exakte API gegen sherpa_onnx-README prüfen; Modell aus Spike 1
    final result = await SherpaOnnxOfflineRecognizer.transcribeFile(
      audioPath: audioPath, language: 'de',
    );
    return result.text;
  }
}
// iOS/macOS: WhisperKitTranscriptionService (flutter_whisper_kit) hinter
// demselben Interface für Apple-Hardware-Beschleunigung
```
- Modell aus **Spike 1** (Größe/Variante) bündeln oder beim ersten Start herunterladen (über WLAN, mit klarer UI).
- Das Rohtranskript wird **immer** gespeichert (`recordings.raw_transcript`).

---

## Teil 6 — Stufe 3: Cleanup & Strukturierung (kleines LLM)

> **Wichtig (Design-Modell):** Das Cleanup zerlegt die Aufnahme **nicht** in
> mehrere Notizen. Es liefert für EINE Aufnahme: einen **zusammenhängenden
> Fließtext** (`cleaned`, Füllwörter raus, bleibt ein Text), kurze **Stichpunkte**
> (`summary`) und die thematischen **Segmente** (`segments`, Teilstrings von
> `cleaned`), die der Classifier anschließend einzelnen Kategorien zuordnet —
> für die Inline-Färbung und die Kategorie-Tags des Eintrags. Eine Aufnahme =
> ein Eintrag-Paket. Referenz: [`Stimme.dc.html`](../../Stimme.dc.html) (3 Tabs:
> Zusammenfassung / Bereinigt / Roh).

### Provider-Abstraktion mit Laufzeit-Fallback
```dart
// domain/services/cleanup_service.dart
class CleanupResult {
  final String cleaned;          // zusammenhängender Fließtext
  final List<String> summary;    // kurze Stichpunkte
  final List<String> segments;   // thematische Phrasen aus cleaned (zum Klassifizieren)
}

abstract class CleanupService {
  Future<CleanupResult> clean(String rawText);
}
```
```dart
// Auswahl zur Laufzeit
Future<CleanupService> resolveCleanupService() async {
  if (await NativeAiCleanup.isAvailable()) {   // flutter_local_ai
    return NativeAiCleanup();
  }
  return GemmaCleanup();                        // flutter_gemma Fallback
}
```

### Das Cleanup-Prompt (streng, „nur sortieren"-konform)

> **Systemanweisung:**
> Du bist ein reines Aufbereitungs-Werkzeug für gesprochene Tagebuch-Notizen. Du bewertest, deutest und interpretierst nicht, gibst keine Ratschläge, erfindest nichts.
>
> Gib **ausschließlich** ein JSON-Objekt zurück mit genau diesen Feldern:
> - `"cleaned"`: der gesäuberte, **zusammenhängende** Fließtext (Füllwörter/Wiederholungen/Versprecher raus, Satzzeichen/Groß-Klein korrigiert, nah am Wortlaut). **Nicht** in einzelne Notizen zerteilen — es bleibt **ein** Text.
> - `"summary"`: 2–4 **sehr kurze Stichpunkte** (je ein knapper Halbsatz, kein ganzer Satz, keine Deutung).
> - `"segments"`: thematische Phrasen, jeweils ein wörtlicher Ausschnitt **aus** `cleaned`; trenne, wenn das Thema wechselt.
>
> **Strikte Regeln:** Inhalt nicht verändern, nichts hinzufügen/weglassen. `cleaned` ist EIN Text. `summary` sind Stichpunkte, keine ganzen Sätze. `segments` sind wörtliche Ausschnitte aus `cleaned`. Nur das JSON-Objekt, kein weiterer Text.
>
> **Rohtext:** `{{TRANSKRIPT}}`

### Parsen & Validieren
```dart
final raw = await llm.generate(prompt);
final jsonStr = _extractJson(raw);          // ```json-Fences entfernen
final parsed = jsonDecode(jsonStr) as Map;
final cleaned  = (parsed['cleaned']  as String?)?.trim() ?? rawText; // Fallback: Roh
final summary  = _stringList(parsed['summary']);
final segments = _stringList(parsed['segments']);
// Ohne Segmente: ganzen Text als eine Phrase klassifizieren.
final segs = segments.isEmpty ? [cleaned] : segments;
```
- Defensiv parsen (kleine Modelle liefern manchmal unsauberes JSON); fehlt ein Feld, auf den Rohtext zurückfallen.
- **Faithfulness-Sicherung:** Rohtranskript bleibt erhalten und ist per Toggle einsehbar.

---

## Teil 7 — Stufe 4: Sortierung (Embeddings)

### Prinzip
1. Jede Kategorie hat eine **Beschreibung** → einmal einbetten = „Prototyp-Vektor" der Kategorie.
2. Jedes **Segment** (und jeden **Stichpunkt**) einbetten.
3. Cosine-Ähnlichkeit Segment↔jede Kategorie → höchste = Zuordnung. Segmente → Inline-Farben + Tags des Eintrags; Stichpunkte → Farbpunkt.
4. **Confidence = Abstand Top-1 zu Top-2.** Klein → unsicher → Nutzer fragen (oder LLM-Stichentscheid, da ohnehin geladen).

> **Umgesetzte Wahl (Spike 3):** `embed()` = **multilingual-e5-small (ONNX int8)** via
> `onnxruntime` + `dart_sentencepiece_tokenizer` (XLM-R `tokenizer.json`). Pipeline:
> tokenisieren → ONNX → **Mean-Pooling mit Maske** → **L2-Norm**. e5-Präfixe:
> Aussage `query: …`, Kategorie `passage: …`. Der Spike-Code (`spike3_embed.dart`) ist
> **seit 2026-07-15 entfernt** (Store-Prep-Aufräumen); reale, verifizierte Referenz ist
> [`lib/data/classifier/embedding_classifier.dart`](../../lib/data/classifier/embedding_classifier.dart)
> (hochskaliert auf e5-**base**, s. u.). Bei L2-normalisierten Vektoren ist Cosine = Dot-Produkt.

```dart
// domain/services/classifier.dart
abstract class Classifier {
  Future<ClassificationResult> classify(String statement, List<Category> cats);
}

class ClassificationResult {
  final String categoryId;
  final double confidence;   // 0..1, Gap Top-1/Top-2
}
```
```dart
// data/classifier/embedding_classifier.dart  (repräsentativ)
class EmbeddingClassifier implements Classifier {
  // Kategorie-Prototypen einmal cachen (bei Kategorieänderung neu bilden)
  Map<String, List<double>> _prototypes = {};

  @override
  Future<ClassificationResult> classify(String text, List<Category> cats) async {
    final v = await embed(text);                 // e5-small via onnxruntime
    final scored = cats.map((c) =>
      (c.id, _cosine(v, _prototypes[c.id]!))).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final gap = scored.length > 1 ? scored[0].$2 - scored[1].$2 : 1.0;
    return ClassificationResult(categoryId: scored.first.$1, confidence: gap);
  }
}
```
- **Schwelle** aus Spike 3 (z. B. `gap < 0.05` → zur Bestätigung markieren).
- **Personalisierung (später, optional):** Jede Nutzer-Korrektur = gelabeltes Beispiel. Daraus kannst du die Prototyp-Vektoren pro Nutzer verschieben (Centroid der bestätigten Beispiele) — bleibt lokal.

---

## Teil 8 — Pipeline-Orchestrierung

Die Stufen werden verkettet und melden **Fortschritt als Stream**, damit die UI live anzeigen kann, wie einsortiert wird.

```dart
// pipeline/pipeline.dart
enum Stage { transcribing, cleaning, classifying, saving, done }

Stream<PipelineEvent> runPipeline(String audioPath) async* {
  yield PipelineEvent(Stage.transcribing);
  final raw = await transcription.transcribe(audioPath);

  // Rohtranskript SOFORT sichern (Bewahre das Rohtranskript).
  var recording = Recording(/* id, userId, rawTranscript: raw, status: cleaning */);
  await repo.saveRecording(recording);

  yield PipelineEvent(Stage.cleaning);
  final r = await cleanup.clean(raw); // {cleaned, summary, segments}

  yield PipelineEvent(Stage.classifying);
  // Segmente klassifizieren → Kategorie-Marks (eine Aufnahme, EIN Paket).
  var i = 0;
  for (final seg in r.segments) {
    final res = await classifier.classify(seg, categories);
    final stmt = Statement(/* recordingId, text: seg, categoryId: res.categoryId,
                               confidence: res.confidence, orderIndex: i++ */);
    await repo.saveStatement(stmt);
    yield PipelineEvent(Stage.classifying, statement: stmt); // Live-Fortschritt
  }
  // Stichpunkte einfärben (jeden Bullet der nächsten Kategorie zuordnen).
  final summary = [for (final t in r.summary)
    SummaryBullet(text: t, categoryId: (await classifier.classify(t, categories)).categoryId)];

  // Recording mit Fließtext + Stichpunkten aktualisieren → das Eintrags-Paket.
  recording = recording.copyWith(
    cleanedText: r.cleaned, summary: summary, status: ProcessingStatus.done);
  await repo.saveRecording(recording);

  yield PipelineEvent(Stage.done);
}
```
- **Eine Aufnahme = ein Eintrag.** Niemals pro Satz eine eigene Notiz speichern.
  `cleaned_text` + `summary` liegen auf dem Recording; die Statements sind nur
  Kategorie-Marks (Phrase + Kategorie) für Inline-Farben und Tags.
- Fehler pro Stufe sauber behandeln (Stufe fehlgeschlagen ≠ ganze Aufnahme verloren;
  Rohtranskript ist schon gesichert; bei Cleanup-Fehler `cleaned = raw` als Fallback).

---

## Teil 9 — UI (das Transparenz-Kernfeature)

### Screens
1. **Setup/Onboarding** — Willkommen-Screen, Privacy-Hinweis (alles lokal), Hinweis „kein Recovery in Phase 1". DB-Schlüssel wird automatisch generiert (kein Passphrasen-Dialog).
2. **Aufnahme** — großer „Reden"-Button, Live-Status, optional Mikro-Pegel. (Live-Transkript = Pseudo-Live/chunked Whisper, später.)
3. **Verarbeitung** — Stufen-Anzeige (Transkribieren → Bereinigen → Sortieren), dann automatisch zum Ergebnis.
4. **Ergebnis (Result)** — die Aufnahme als **ein Paket** mit 3 Tabs: **Zusammenfassung** (kurze Stichpunkte, farbig) · **Bereinigt** (zusammenhängender Fließtext, Kategorie-Phrasen farbig inline) · **Roh** (Rohtranskript). Plus Kategorie-Tags des Eintrags. Aktionen: Im Journal speichern / Verwerfen.
5. **Timeline (Journal) + Home „Zuletzt"** — **eine Karte pro Aufnahme** (nicht pro Satz!), farbige Kategorie-Punkte, nach Datum gruppiert, filterbar.
6. **Eintrag-Detail** — dieselben 3 Tabs; Aktion **„Kategorie ändern"** pro Mark (Korrektur → `userConfirmed = true`, fließt in Personalisierung). Rohtranskript ist der „Roh"-Tab.
7. **Kategorienverwaltung** — Name, Farbe, Beschreibung (die Beschreibung speist die Embedding-Prototypen).

### Live-Anzeige an den Pipeline-Stream hängen
```dart
ref.watch(pipelineProvider).when(
  data: (event) => /* Stufe anzeigen; bei event.statement Karte einfliegen lassen */,
  loading: () => const ProgressIndicator(),
  error: (e, _) => ErrorBanner(e),
);
```

### Startschema der Kategorien (vorbefüllen)
Mentale Gesundheit (rosa), Beruf/Arbeit (blau), Familie (grün), Beziehungen (violett), Körper/Gesundheit (türkis), Finanzen (gelb), Alltag/Sonstiges (grau). Beschreibungen mitgeben, damit Zero-Shot ab dem ersten Eintrag funktioniert.

---

## Teil 10 — Tests & Qualitätssicherung

- **Faithfulness-Test (wichtigster Test):** Sammle Roh→Clean-Paare. Prüfe automatisiert/halbautomatisch, dass keine Fakten hinzukommen oder verschwinden. Das schützt dein „nicht interpretieren"-Prinzip vor Modell-Drift.
- **Klassifikations-Harness:** Der gelabelte Satz aus Spike 3 als wiederholbarer Test → Trefferquote bei jedem Modell-/Schwellen-Wechsel messen.
- **Geräte-Profiling:** Latenz & Speicher auf dem schwächsten Zielgerät messen (Kipppunkt-Kontrolle).
- **Unit-Tests** für die Service-Interfaces mit Fake-Implementierungen (dank der Abstraktion aus Teil 2 leicht).

---

## Teil 11 — Definition of Done & Übergang zu Phase 2

**Phase 1 ist fertig, wenn:**
- Du auf **einem** Gerät reden kannst und daraus eine **farbig sortierte, lesbare** Timeline entsteht.
- Das **Rohtranskript** jederzeit einsehbar ist und du **Kategorien korrigieren** kannst.
- Alle Daten **lokal verschlüsselt** liegen (SQLCipher), nichts verlässt das Gerät.
- Die Verarbeitung **offline** läuft.
- Latenz/Speicher auf dem Zielgerät akzeptabel sind.

**Bewusst noch offen (Phase 2/3):**
- Multi-Device-Sync (PowerSync `connect` + self-hostbarer Dienst).
- E2EE über Netz (libsodium: Inhalte vor dem Sync verschlüsseln, Argon2id-Schlüssel, Gerätekopplung per QR).
- Recovery-Key-Flow, Accounts, Self-Host-Paket (Docker), optionaler eigener LLM-Endpoint.
- Geschäftsmodell/Billing.

> Weil das Datenmodell (UUIDs, `updated_at`, `user_id`, klare Verschlüsselungsgrenze) und die `JournalRepository`-Abstraktion von Anfang an sync-fähig sind, ist Phase 2 ein **Anbau**, kein Umbau. Genau das war der Sinn von Plan A.

---

### Empfohlene Reihenfolge zum Loslegen
1. Teil 0 (Umgebung) → 2. Teil 1 (Spikes, Modelle festlegen) → 3. Teil 2–4 (Skelett, Datenmodell, verschlüsselte DB) → 4. Teil 5 (reden + transkribieren sichtbar machen) → 5. Teil 6+7 (cleanup + sortieren) → 6. Teil 8+9 (verketten + Live-UI) → 7. Teil 10 (Tests) → Done.

Bau es **vertikal**: lieber früh eine durchgehende, hässliche Kette (reden→Timeline) als jede Stufe perfekt einzeln. Sobald der ganze Loop einmal läuft, verbesserst du die schwächste Stelle zuerst — und das wird laut Spikes vermutlich die Transkription oder das Cleanup sein, nicht die Sortierung.

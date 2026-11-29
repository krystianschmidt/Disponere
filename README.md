# Disponere — KI-Sprachtagebuch

> **English summary.** Disponere is an offline-first, end-to-end encrypted voice
> journal. You talk instead of typing; the app transcribes the recording **on the
> device** (Whisper small via sherpa_onnx), cleans and segments it with a small local
> LLM (Qwen 2.5 1.5B) and sorts each statement into colour-coded areas of life using
> multilingual embeddings (multilingual-e5, ONNX). No cloud AI is involved; data
> only leaves the device encrypted (libsodium, Argon2id, SQLCipher). A self-hostable
> sync backend (Postgres, PowerSync, Caddy via Docker Compose) is in progress.
>
> **Stack:** Flutter/Dart, 55 test files, GitHub Actions CI including checks for the
> security properties.
>
> **How it is built:** solo project (since 06/2026). The code is written largely by
> AI coding agents (OpenAI Codex), steered through [OpenSpec](openspec/)
> specifications, tests and the workflow in [`docs/AI-WORKFLOW.md`](docs/AI-WORKFLOW.md).
> The rest of the documentation is in German.

Sprich frei, statt zu schreiben. Disponere transkribiert Audio **lokal**, bereinigt
und segmentiert es per kleinem LLM und sortiert die Aussagen per Embeddings
automatisch in farbkodierte Lebensbereiche. Die KI **ordnet nur** — sie
interpretiert, bewertet oder coacht nicht. Verarbeitung und Speicher bleiben
vollständig on-device; Daten verlassen das Gerät ausschließlich als Chiffrat.

> Cross-Platform (Flutter), offline-first, Ende-zu-Ende verschlüsselt.

---

## Status

**Phase 1 (Lokaler MVP) ✅ abgeschlossen & am Gerät abgenommen** (2026-07-08). Die
durchgehende Kette reden → farbige Timeline läuft on-device, verschlüsselt, offline.
**Phase 2** (Multi-Device + E2EE) läuft. Fertig: voller Edit-Modus (inkl.
Markdown-Export), Aufgaben-Tab, Kategorien, Live-Transkript, Mehrsprachigkeit (6),
und das **E2EE-Fundament** — stabile User-ID (AP-0), Crypto-Layer libsodium (AP-1,
geräteverifiziert), verschlüsselnde Repository-Grenze (AP-2, isoliert). Das
self-hostbare Sync-Backend ist geplant + als Bundle gebaut ([`self-host/`](self-host/README.md), AP-3);
das Client-Gerüst dafür (`SupabaseConnector`) ist vorgebaut, aber noch nicht live. Offen sind
Sync live schalten (AP-4), Recovery-/Kopplungs-UX (AP-5/6).

Aktueller On-Device-Stack (dimensioniert auf Mittelklasse ab ~2021, Android 12+):

| Stufe | Technik | Ergebnis |
|---|---|---|
| STT | sherpa_onnx · **Whisper small** (~358 MB) | maßgebliche `raw_transcript` beim Stopp, mehrsprachig-fähig |
| Cleanup/Segmentierung | flutter_gemma · **Qwen 2.5 1.5B** Instruct | strikt wörtlich, Guards gegen Erfindung/Übersetzung |
| Sortierung | onnxruntime · **multilingual-e5-base (ONNX int8, ~266 MB)** | Centroid-Prototypen + Neutral-Referenz, Gold 63/65 |

Entscheidungen & Spike-Historie: **[docs/konzept/Spike-Ergebnisse_Phase0.md](docs/konzept/Spike-Ergebnisse_Phase0.md)**.
Wo wir gerade stehen: **[docs/STATUS.md](docs/STATUS.md)** · Phase-2-Einstieg: **[docs/phase2/Uebergabe_Phase2.md](docs/phase2/Uebergabe_Phase2.md)**.

---

## Schnellstart

```bash
flutter pub get
flutter run            # Android-Gerät/Emulator anschließen
```

Für Änderungen gilt der spec-getriebene AI-Workflow: zuerst [`AGENTS.md`](AGENTS.md),
dann [`docs/AI-WORKFLOW.md`](docs/AI-WORKFLOW.md) lesen. Neues Verhalten und
Architekturänderungen werden vor der Implementierung als OpenSpec-Change unter
[`openspec/changes/`](openspec/changes/) beschrieben. Das gemeinsame lokale und
CI-Gate ist:

```bash
./scripts/check.sh
```

Beim ersten Start lädt die App die drei Modelle selbst herunter (Whisper small,
Qwen 1.5B, e5-base) und legt sie lokal ab — WLAN + Zeit einplanen. Das ist gewollt;
die Modelle sind zu groß fürs APK.

Release-Build (am Gerät wird im Release getestet, mit einkompiliertem Build-Zeitstempel):

```bash
flutter build apk --release "--dart-define=DISPONERE_BUILD_TIME=$(Get-Date -Format 'yyyy-MM-dd HH:mm')"
```

Die App zeigt die volle MVP-Oberfläche (Aufnehmen · Journal · Aufgaben · Einstellungen).

### Voraussetzungen
- Flutter ≥ 3.44 (stable)
- Android SDK Platform 34–36 installiert (das `onnxruntime`-Plugin verlangt
  compileSdk ≥ 34; siehe [android/build.gradle.kts](android/build.gradle.kts))
- Zum Testen ein echtes Gerät empfohlen (Modell-Inferenz)

---

## Architektur in einem Bild

```
Audio ──► TranscriptionService ──► CleanupService ──► Classifier ──► JournalRepository
          (sherpa Whisper)         (Qwen via gemma)    (e5/ONNX)      (PowerSync/SQLCipher)
             │                          │                  │               │
             └─ raw_transcript wird ZUERST gespeichert ────┘               │
                                                                   verschlüsselte Timeline
```

- **Domain-Interfaces** (`lib/domain/services/`) sind abstrakt; Implementierungen
  liegen in `lib/data/`. Features verdrahten nie direkt gegen Implementierungen.
- **Pipeline** (`lib/pipeline/pipeline.dart`) orchestriert die Stufen und meldet
  Fortschritt als `Stream<PipelineEvent>` für die Live-Sortier-Anzeige.
- **Fail pro Stufe:** Schlägt Cleanup/Classify fehl, bleibt das bereits
  gesicherte Rohtranskript erhalten.
- **Sync-fähig ab Tag 1:** UUID-PKs, `updated_at` und `user_id` überall
  (Phase-1-Default `local`). Kein `db.connect()` in Phase 1.

Vollständige Architektur & Regeln: **[CLAUDE.md](CLAUDE.md)**.

---

## Projektstruktur

```
lib/
├── main.dart                 # Init: sherpa-Bindings, flutter_gemma-Engine
├── app.dart                  # MaterialApp + Theme
├── core/
│   ├── db/                   # PowerSync + SQLCipher (verschlüsselte DB, Schlüssel im Secure Storage)
│   ├── di/providers.dart     # Riverpod-Verdrahtung
│   ├── result.dart           # Result<T> = Ok | Err
│   └── theme/
├── domain/
│   ├── models/               # Recording, Statement, Category, ProcessingStatus
│   └── services/             # abstrakte Interfaces (Transcription, Cleanup, Classifier, Repository)
├── data/                     # Implementierungen (sherpa/gemma/e5) + PowerSync-Repository
├── core/text/                # deterministische Textlogik (Aufgaben-Extraktion, Satz-Split, Wort-Marks)
├── pipeline/pipeline.dart    # Stufen-Orchestrierung
└── features/
    ├── capture/              # Aufnahme → Processing → Ergebnis
    ├── journal/              # Timeline + Detail (3 Tabs, Edit-Modus)
    ├── tasks/                # Aufgaben-Tab (nach Kategorie)
    └── shell/                # Bottom-Nav (Aufnehmen · Journal · Aufgaben · Einstellungen)
docs/                         # konzept/ · phase1/ · phase2/ · design/ (Übersicht: docs/README.md)
```

---

## Datenschutz / harte Regeln

- **Nur on-device verarbeiten.** Keine Cloud-LLM-Aufrufe, keine Audio-/Transkript-Übertragung.
- **Nie unverschlüsselt speichern.** SQLCipher (AES-256) ist immer aktiv.
- **Die KI ordnet nur.** Cleanup bereinigt/segmentiert, Embeddings klassifizieren —
  keine Meinungen, keine Interpretation.
- **Rohtranskript bewahren.** `recordings.raw_transcript` wird immer zuerst gespeichert.

---

## Dokumentation

Vollständige Übersicht: **[docs/README.md](docs/README.md)**. Einstiege:

- [CLAUDE.md](CLAUDE.md) — Tech-Stack, harte Architektur-Regeln, Phasenplan
- [AGENTS.md](AGENTS.md) — verbindlicher Repository-Arbeitsvertrag für Codex und andere Coding Agents
- [docs/AI-WORKFLOW.md](docs/AI-WORKFLOW.md) — OpenSpec-Lebenszyklus, Definition of Done und AI-Review-Checkliste
- [docs/STATUS.md](docs/STATUS.md) — lebender Arbeitsstand (zuerst lesen)
- [docs/konzept/Konzept_KI-Sprachtagebuch_Plan.md](docs/konzept/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Datenschutzkonzept, Kategorien
- [docs/konzept/Pipeline-Kontrakt.md](docs/konzept/Pipeline-Kontrakt.md) — Zielbild pro Pipeline-Stufe (Prüfmaßstab bei Qualitätsfragen)
- [docs/phase1/Implementierung_Phase0-1_Lokaler-MVP.md](docs/phase1/Implementierung_Phase0-1_Lokaler-MVP.md) — Implementierungs-Leitfaden Phase 0 & 1
- [docs/phase2/Uebergabe_Phase2.md](docs/phase2/Uebergabe_Phase2.md) — Phase-2-Einstieg (Stand, offene Pakete, Erkenntnisse)
- [docs/konzept/Spike-Ergebnisse_Phase0.md](docs/konzept/Spike-Ergebnisse_Phase0.md) — Entscheidungsprotokoll der Spikes (inkl. EmbeddingGemma→e5-Pivot)

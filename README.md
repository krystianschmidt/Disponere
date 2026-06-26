# Disponere — KI-Sprachtagebuch

Sprich frei, statt zu schreiben. Disponere transkribiert Audio **lokal**, bereinigt
und segmentiert es per kleinem LLM und sortiert die Aussagen per Embeddings
automatisch in farbkodierte Lebensbereiche. Die KI **ordnet nur** — sie
interpretiert, bewertet oder coacht nicht. Verarbeitung und Speicher bleiben
vollständig on-device; Daten verlassen das Gerät ausschließlich als Chiffrat.

> Cross-Platform (Flutter), offline-first, Ende-zu-Ende verschlüsselt.

---

## Status

**Phase 0 (Vorbereitung) abgeschlossen.** Alle vier Modell-Spikes laufen auf dem
Referenzgerät (Galaxy S9, Android 10):

| Stufe | Technik | Spike | Ergebnis |
|---|---|---|---|
| STT | sherpa_onnx · Whisper tiny | 1 | ✅ ~4.5 s / kurze Aufnahme |
| Cleanup/Segmentierung | flutter_gemma · Qwen 2.5 0.5B | 2 | ✅ valides JSON |
| Sortierung | onnxruntime · **multilingual-e5-small (ONNX int8)** | 3 | ✅ ~29 ms/Embedding, Confidence-Gating greift |
| Geräte-Matrix | — | 4 | ✅ ganze Kette auf Android 10 |

Details und die getroffenen Entscheidungen: **[docs/Spike-Ergebnisse_Phase0.md](docs/Spike-Ergebnisse_Phase0.md)**.

Als Nächstes: **Phase 1 — Lokaler MVP** (durchgehende Kette reden → farbige Timeline).

---

## Schnellstart

```bash
flutter pub get
flutter run            # Android-Gerät/Emulator anschließen
```

Beim ersten Start lädt jeder Spike sein Modell selbst herunter (STT-, LLM- bzw.
Embedding-Modell) und legt es lokal ab. Das ist gewollt — die Modelle sind zu
groß fürs APK.

Das aktuelle UI ist die **Spike-Werkbank** (Tabs STT · LLM · Embed · Gerät), mit
der die Phase-0-Bausteine einzeln getestet werden.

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
├── data/                     # Implementierungen der Interfaces (Phase-1-Stubs + Repository)
├── pipeline/pipeline.dart    # Stufen-Orchestrierung
└── features/
    ├── spikes/               # Phase-0-Werkbank (1 STT, 2 LLM, 3 Embed, 4 Gerät)
    └── …                     # capture/home/journal/shell (Phase-1-Gerüst)
docs/                         # Konzept, Implementierungs-Leitfaden, Spike-Ergebnisse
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

- [CLAUDE.md](CLAUDE.md) — Tech-Stack, Architektur-Regeln, Phasenplan
- [docs/Konzept_KI-Sprachtagebuch_Plan.md](docs/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Datenschutzkonzept, Kategorien
- [docs/Implementierung_Phase0-1_Lokaler-MVP.md](docs/Implementierung_Phase0-1_Lokaler-MVP.md) — Implementierungs-Leitfaden Phase 0 & 1
- [docs/Spike-Ergebnisse_Phase0.md](docs/Spike-Ergebnisse_Phase0.md) — Entscheidungsprotokoll der Spikes (inkl. EmbeddingGemma→e5-Pivot)

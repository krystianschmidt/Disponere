# Disponere — KI-Sprachtagebuch

Disponere ist ein Flutter-App, bei der Nutzer frei sprechen statt schreiben: Audio wird lokal transkribiert, per kleinem LLM bereinigt und segmentiert, und per Embeddings automatisch in farbkodierte Lebensbereiche einsortiert. Die KI ordnet nur — sie interpretiert, bewertet oder coacht nicht. Verarbeitung und Speicher bleiben vollständig on-device; Daten verlassen das Gerät ausschließlich als Chiffrat.

---

## Tech-Stack

| Schicht | Tool | Version |
|---|---|---|
| App-Framework | Flutter (Dart), cross-platform | aktuell stabil |
| State Management | flutter_riverpod | ^2.5.1 |
| Lokale DB + Verschlüsselung | powersync (enthält SQLCipher AES-256) | ^2.0.0 |
| Schlüsselspeicher | flutter_secure_storage | ^9.2.2 |
| Audio-Aufnahme | record | ^5.1.2 |
| Berechtigungen | permission_handler | ^11.3.1 |
| STT on-device | **sherpa_onnx** · Whisper tiny (Spike 1 ✓) | ^1.13.3 |
| Cleanup-LLM | **flutter_gemma** (MediaPipe) · Qwen 2.5 0.5B Instruct (Spike 2 ✓) | ^1.1.1 |
| Embedding-Runtime | **onnxruntime** + dart_sentencepiece_tokenizer (Spike 3 ✓) | ^1.4.1 / ^1.3.2 |
| Embedding-Modell | **intfloat/multilingual-e5-small** ONNX int8 (~118 MB, MIT, kein Token) | Spike 3 ✓ |
| UUIDs | uuid | ^4.4.0 |
| Phase 2+: E2EE | libsodium (sodium_libs), Argon2id | — |
| Phase 2+: Sync | PowerSync `connect()` | bereits im SDK |

---

## Harte Architektur-Regeln

- **Verarbeite ausschließlich on-device.** Keine Cloud-LLM-Aufrufe, keine Audio- oder Transkript-Übertragung.
- **Speichere niemals unverschlüsselt.** SQLCipher ist immer aktiv; Klartext darf nicht auf die Platte.
- **Lass die KI nur sortieren.** Das LLM bereinigt und segmentiert. Embeddings klassifizieren. Weder fügt Code Meinungen hinzu, noch lässt er das Modell interpretieren oder raten.
- **Halte die Domain-Interfaces abstrakt.** `TranscriptionService`, `CleanupService`, `Classifier` und `JournalRepository` leben in `domain/services/`; Implementierungen in `data/`. Niemals direkt in Features verdrahten.
- **Lege das Datenmodell sync-fähig an — von Tag 1.** UUID v4 als PK (kein Auto-Increment), `updated_at` überall, `user_id` auf allen Entitäten (Phase-1-Default ist `local`).
- **Bewahre das Rohtranskript.** `recordings.raw_transcript` wird immer zuerst gespeichert, bevor LLM oder Classifier laufen. Ein späterer Fehler darf es nicht löschen.
- **Fail per Stufe, nicht global.** Schlägt Cleanup oder Classify fehl, bleibt das bereits gespeicherte Rohtranskript erhalten; die Pipeline meldet den Fehler ohne Datenverlust.
- **Verbinde PowerSync nicht in Phase 1.** `db.connect()` bleibt weg; Sync ist in Phase 2 ein reiner Anbau.
- **Keine Auto-Increment-IDs.** Sie brechen den späteren Sync.

---

## Phasenplan

| Phase | Ziel | Status |
|---|---|---|
| **Phase 0 — Vorbereitung** | Vier Modell-Spikes (alle ✓ auf S9/Android 10), Entscheidungen getroffen (sherpa_onnx, Qwen, **e5-small/ONNX**, Single-Label, Auto-Key), Flutter-Gerüst steht | **✅ abgeschlossen** |
| **Phase 1 — Lokaler MVP** | Vollständige Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline, on-device, verschlüsselt, kein Sync | **← wir sind hier** |
| **Phase 2 — Multi-Device + E2EE** | PowerSync-Sync, libsodium-E2EE vor Sync, Schlüssel-/Recovery-UX, Gerätekopplung per QR | — |
| **Phase 3 — Self-Host + Store** | Dockerisierter self-hosted PowerSync, Accounts/Auth, Billing, App-Store-Listings | — |
| **Phase 4 — Confidential Cloud** | Server-KI in attestierter Enklave für schwache Geräte (optional, nach Marktvalidierung) | — |

Definition of Done Phase 1: reden → sortierte, farbige Timeline auf einem Gerät, Rohtranskript einsehbar, Kategorien korrigierbar, alles verschlüsselt offline.

> **Phase-0-Notiz:** Klassifikation läuft über Embeddings (e5-small/ONNX), **nicht**
> EmbeddingGemma/LiteRT — dessen Prebuilt verlangt Android 12+ und fällt auf
> älteren Geräten aus. Begründung, Spike-Ergebnisse und die native
> `libonnxruntime.so`-Auflösung: siehe [docs/Spike-Ergebnisse_Phase0.md](docs/Spike-Ergebnisse_Phase0.md).

---

## Detail-Dokumentation

- [docs/Konzept_KI-Sprachtagebuch_Plan.md](docs/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Architektur, Betriebsmodi, Datenschutzkonzept, Kategorien, Risiken, offene Entscheidungen
- [docs/Implementierung_Phase0-1_Lokaler-MVP.md](docs/Implementierung_Phase0-1_Lokaler-MVP.md) — Vollständiger Implementierungs-Leitfaden für Phase 0 & 1: Spike-Anleitung, Ordnerstruktur, Datenmodell, DB-Setup, Pipeline-Code, UI-Screens, Tests, Definition of Done
- [docs/Spike-Ergebnisse_Phase0.md](docs/Spike-Ergebnisse_Phase0.md) — Entscheidungsprotokoll der vier Spikes: Ergebnisse, der EmbeddingGemma→e5-Pivot (Android-12-Floor) und die native `libonnxruntime.so`-Auflösung
- [docs/Uebergabe_Phase1.md](docs/Uebergabe_Phase1.md) — **Übergabeprotokoll für den Start von Phase 1**: was steht, was fehlt, Aufgaben in Reihenfolge, Stolperfallen, Verifizieren. Einstieg für eine frische Session

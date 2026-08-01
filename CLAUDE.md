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
| Audio-Aufnahme | record | ^7.1.0 |
| STT on-device | **sherpa_onnx** · Whisper **small** (~358 MB; base/tiny waren zu ungenau) | ^1.10.30 |
| Cleanup-LLM | **flutter_gemma** (MediaPipe) · Qwen 2.5 **1.5B** Instruct, `.task` **ekv1280** (ekv4096 crasht nativ) | ^1.1.1 |
| Embedding-Runtime | **onnxruntime** + dart_sentencepiece_tokenizer (Spike 3 ✓) | ^1.4.1 / ^1.3.2 |
| Embedding-Modell | **intfloat/multilingual-e5-base** ONNX int8 (~266 MB, MIT) · Centroid-Prototypen **nativ pro Aufnahme-Sprache** + gleichsprachige Neutral-Referenz (Marge **0.004**, optional pro Sprache übersteuerbar → 87,5 % Treffer / 100 % Neutral-Ablehnung de; PC-Smoke IT/ES/FR 14/14). e5-large gemessen **schlechter** (73 % vs 80 %), e5-small zu schwach. LLM-Klassifikator geprüft & verworfen (kleine LLMs schlagen Embeddings nicht — BTZSC) | Test-gegated |
| UUIDs | uuid | ^4.4.0 |
| Markdown-Export/Teilen | share_plus (System-Teilen-Sheet, `.md`-Export) | ^12.0.2 |
| Phase 2+: E2EE | **libsodium** via `sodium_libs` · Argon2id (AP-1 ✅ implementiert; `KeyManager`/`ContentCipher`, Passphrase→KEK→DEK, DEK zweifach gewrappt). `sodium_libs` ist „discontinued→sodium v4" (v4 SDK-inkompatibel, `TODO(phase3)`) | ^3.4.6 |
| Phase 2+: Sync | PowerSync `connect()` | bereits im SDK |
| Phase 2+: Backend-Client | supabase_flutter (Auth/Sync-Client für den self-hosted Stack, AP-3/AP-4; `SupabaseConnector` vorgebaut, `connect()` noch nicht live) | ^2.16.0 |

---

## Harte Architektur-Regeln

- **Verarbeite ausschließlich on-device.** Keine Cloud-LLM-Aufrufe, keine Audio- oder Transkript-Übertragung.
- **Speichere niemals unverschlüsselt.** SQLCipher ist immer aktiv; Klartext darf nicht auf die Platte. **Jede bewusste Abweichung** von dieser und der On-Device-Regel steht im [Sicherheits-Register](docs/konzept/Sicherheits-Register.md) — mit Risiko, Entscheidung und **Fälligkeits-Gate**. Eine Ausnahme ohne Gate ist unzulässig; wer eine einführt, trägt sie dort ein. Das Register ist die alleinige Quelle dafür (STATUS/CLAUDE wiederholen die Warnungen nicht).
- **Kein Datenabfluss an Android vorbei.** `android:allowBackup="false"` + `backup_rules.xml`/`data_extraction_rules.xml` schließen Auto-Backup **und** Geräte-Transfer aus. Ohne das wandern SQLCipher-DB, Schlüsselspeicher (mit dem DB-Schlüssel!) und die Klartext-WAVs gemeinsam in ein Google-Konto — die At-rest-Verschlüsselung wäre wertlos. Ein CI-Schritt hält den Riegel; nicht ohne Ersatz entfernen.
- **Lass die KI nur sortieren.** Das LLM bereinigt und segmentiert. Embeddings klassifizieren — **nativ pro Aufnahme-Sprache** (Query + Prototyp + Neutral gleichsprachig; native Default-Prototypen aus `defaultCategoriesFor`, damit fremdsprachige Aufnahmen nicht über-abgelehnt werden — Fix 2026-07-11, PC-Messung IT/ES/FR 0→100 %; Deutsch byte-identisch). Weder fügt Code Meinungen hinzu, noch lässt er das Modell interpretieren oder raten. **Auto-Aufgaben (HYBRID):** deterministischer Intent-Marker-Vorfilter je Sprache (`LanguageConfig.taskMarkers` minus `taskExcludeMarkers`, hohe Recall) + LLM-ja/nein je Kandidat (`CleanupService.extractTasks`, Ausgabe 1/0) — zuverlässiger als das Herauspicken aus einer Liste (1.5B; PC-Messung de 6/6 · es 3/3 Recall+Precision). Aufgabentext bleibt wörtlich das Segment; die alte de-Regex (`task_extraction.dart` + `autoTasks`) ist **entfernt** (2026-07-23; Historie im git). Toggle `DISPONERE_AUTO_TASKS`.
- **Eine Aufnahme = ein Eintrag-Paket.** Niemals pro Satz eine eigene Notiz speichern. Das Cleanup liefert EINEN zusammenhängenden Fließtext (`cleaned_text`); die kurzen Stichpunkte (`summary`) verdichtet ein LLM-Schritt (`CleanupService.summarize`) aus den Kernaussagen des **bereinigten Textes** — eingeordnete Segmente bevorzugt (sie tragen Kategorie/Farbe), nicht eingeordnete füllen auf; die Zusammenfassung hängt **nicht** am Klassifikations-Erfolg ([Pipeline-Kontrakt](docs/konzept/Pipeline-Kontrakt.md) Stufe 4, entschieden 2026-07-06 nach Geräte-Test). 1:1 (Bullet i ↔ Segment i, Kategorie/Farbe bleiben), **mit Deutsch-/Anzahl-/Echo-Guard und wörtlichem Fallback** (falsche Anzahl/Übersetzung/Prompt-Echo/Fehler → die Pipeline nimmt den wörtlichen Satz). Die KI verdichtet also nur Vorhandenes, sie erfindet nichts. *(Historie: früher rein extraktiv, weil Qwen frei halluzinierte — die geführte 1:1-Verdichtung + Guards heben diese Einschränkung auf, entschieden 2026-07-04.)* Die Segmentierung dient nur dazu, Phrasen zu klassifizieren (Inline-Farben + Kategorie-Tags des Eintrags). Timeline/Home zeigen **eine Karte pro Aufnahme** mit mehreren Kategorie-Punkten. Quelle/Referenz: [Stimme.dc.html](Stimme.dc.html) (interaktives Design-Mockup) — die 3 Tabs Zusammenfassung (Stichpunkte) / Bereinigt (Fließtext, farbig) / Roh.
- **Halte die Domain-Interfaces abstrakt.** `TranscriptionService`, `CleanupService`, `Classifier` und `JournalRepository` leben in `domain/services/`; Implementierungen in `data/`. Niemals direkt in Features verdrahten.
- **Lege das Datenmodell sync-fähig an — von Tag 1.** UUID v4 als PK (kein Auto-Increment), `updated_at` überall, `user_id` auf allen Entitäten (Phase-1-Default ist `local`).
- **Bewahre das Rohtranskript.** `recordings.raw_transcript` wird immer separat und zuerst gespeichert, bevor LLM oder Classifier laufen. Ein späterer Fehler darf es weder löschen noch einen zuvor konsistenten Statement-Stand vorzeitig ersetzen.
- **Der finale Pipeline-Abschluss ist atomar.** `Recording(status='ready')` und die vollständige Statement-Liste werden ausschließlich über `JournalRepository.completeProcessing` als ein All-or-nothing-Paket geschrieben. Erst nach dessen `Ok` dürfen `PipelineStatementReady` und `PipelineDone` erscheinen. Auto-Aufgaben folgen danach bewusst fail-soft. Cleanup-/Classifier-Modellfehler behalten ihre deterministischen Fallbacks; ein Persistenzfehler ist fatal, bleibt als retrybare Job-Karte sichtbar und verliert den Rohtranskript-Anker nicht.
- **„Fertig zur Ansicht" ist ein PERSISTENTER Zustand, kein Speicher-Flag.** Die Pipeline beendet einen Eintrag mit `status='ready'` (verarbeitet, aber vom Nutzer noch nicht bestätigt) — **nicht** `done`. Erst „Im Journal speichern"/„Speichern & bearbeiten" im Ergebnis-Screen setzt `done`; die Timeline (`journalEntriesProvider`) zeigt ausschließlich `done`. So überlebt der „fertig zur Ansicht"-Zustand ein App-Schließen: die Recovery bringt `ready`-Einträge als Job-Karte zurück, statt sie stillschweigend als angenommen in die Timeline zu übernehmen. Der durable Anker beim Einreihen wird deshalb `transcribing` (Audio) bzw. `cleaning` (Text) → `ready` → `done`.
- **Job-Retry ist single-flight und folgt dem persistenten Status.** `ActiveJobController` reserviert einen Fehlerjob vor jedem asynchronen Read transient als `retrying`; überlappende Aufrufe sind idempotent, und ein währenddessen entfernter Job bleibt entfernt. `transcribing` wiederholt STT mit demselben Anker und derselben WAV, ein unfertiger Anker mit Rohtranskript läuft über `resume`, und `ready` kehrt ohne Queue-, Modell- oder Persistenzlauf nach `done` zurück. STT- und Resume-Retries behalten die ursprüngliche Kategorie-/Unterkategorie-Beschränkung; ein Fehler darf die bewusst eingeschränkte Klassifikation nicht auf alle Kategorien erweitern. Damit existiert pro Job-ID höchstens ein aktiver Pipeline-Lauf und ein reiner Ergebnis-Lade-Retry mutiert weder Statements noch Auto-Aufgaben.
- **Verarbeitung läuft im Hintergrund weiter — über einen Foreground-Service.** Android friert einen Prozess ein, sobald die App in den Hintergrund geht; CPU-Arbeit (Whisper + Qwen) würde pausieren. Deshalb hält [ProcessingForegroundService](lib/core/background/processing_foreground_service.dart) (`flutter_foreground_task`, Typ `dataSync`) den Prozess am Leben, solange Jobs laufen **oder warten**; ist die Queue leer, stoppt er automatisch. Die dauerhafte Benachrichtigung ist **Android-Vorgabe**, keine Design-Wahl. Es läuft bewusst **kein Task-Isolate** — die Pipeline bleibt im Haupt-Isolate, der Service verhindert nur das Einfrieren. Wischt der Nutzer die App aus dem Verlauf, endet der Service mit dem Prozess (`stopWithTask`) — dann läuft nichts weiter, und die Crash-Recovery nimmt die Notiz beim nächsten Start auf. Best-effort: fehlt die Benachrichtigungs-Erlaubnis (Android 13+), wird das nur geloggt.
- **Crash-Recovery: eine unterbrochene Verarbeitung darf keine Notiz verlieren.** `ActiveJobController.enqueue` wartet den durablen Anker (`recordings` mit `status='transcribing'`, `audio_path`, beziehungsweise `cleaning` für Text) ab und veröffentlicht/startet erst nach dessen `Ok` einen Job. Bis dahin besitzt der `ProcessingScreen` die WAV und löscht sie beim Verlassen des sichtbaren Retry-Zustands; ein Route-Abbau während des noch offenen Anchor-Writes wartet dessen Ergebnis ab, damit ein späteres `Ok` keinen Job ohne WAV startet. Die Aufnahme-WAV liegt in `application-support/pending_audio` (überlebt einen Neustart) und wird gelöscht, sobald das Rohtranskript in der verschlüsselten DB steht. Ein STT-Fehler behält denselben `transcribing`-Anker und die WAV für Retry; erfolgreicher Retry oder expliziter Job-Abbruch räumen die Datei auf. Beim App-Start nimmt der `RecoveryService` ([lib/core/recovery/](lib/core/recovery/recovery_service.dart), aufgerufen im Bootstrap) alle `status != done`-Einträge wieder auf: `cleaning`/`classifying`/`summarizing` → Stufen 2–4 aus dem Rohtranskript neu (`JournalPipeline.resume`, kein STT), `transcribing` + WAV vorhanden → erneut transkribieren (`JournalPipeline.run` mit vorhandener `recordingId`/`createdAt`), sonst (kein Audio/kein Text) entfernt; verwaiste WAVs werden gelöscht. Recovery-Jobs laufen wie minimierte Jobs; `id`/`createdAt` und ein zuvor konsistenter Statement-Stand bleiben bis zum erfolgreichen atomaren Ersatz erhalten. Diese durable, unverschlüsselte WAV bis zur STT ist die bewusste Ausnahme zur „Klartext nicht auf die Platte"-Regel; Recording-, Processing- und Active-Job-Schicht besitzen sie nacheinander jeweils genau einmal.
- **Temporäre Exporte sind eng begrenzter Klartext.** Markdown fürs System-Share-Sheet liegt nur unter dem app-eigenen Temp-Unterordner `disponere_markdown_exports`, intern unter UUID-Namen. Der Anzeigename ist ausschließlich Share-Metadatum. Die Datei wird in `finally` nach Erfolg, Abbruch und Fehler gelöscht; der Bootstrap entfernt ausschließlich Reste dieses Unterordners best-effort. Details und Risiko stehen im [Sicherheits-Register](docs/konzept/Sicherheits-Register.md).
- **Verbinde PowerSync nicht in Phase 1.** `db.connect()` bleibt weg; Sync ist in Phase 2 ein reiner Anbau.
- **Keine Auto-Increment-IDs.** Sie brechen den späteren Sync.
- **Geräte-Floor = Mittelklasse ab ~2021 (Android 12+, ~6–8 GB RAM).** Entschieden 2026-06-27. Der S9 (2018, Android 10) war der Phase-0-De-Risk-Boden, **nicht** das Markt-Minimum — er liegt jetzt **unter** dem Floor. Modelle werden auf diesen Floor dimensioniert (Whisper small, Qwen 1.5B), nicht auf das schwächste denkbare Gerät. Schwächere Geräte später über Confidential Cloud (Phase 4), nicht durch Qualitätsabsenkung für alle. Testgerät muss Android 12+ sein.
- **Live-Transkript = Pseudo-Live (chunked Whisper).** Whisper läuft während der Aufnahme in Intervallen auf Audio-Chunks für eine verzögerte Vorschau (1–3 s Lag); dasselbe Modell liefert beim Stopp die maßgebliche `raw_transcript`. Kein zweites STT-Modell, bleibt mehrsprachig. Echtes Streaming-STT (z. B. Kroko) wurde wegen Pro-Sprache-Bindung + CC-BY-SA verworfen. **Umsetzungsstand: auf Phase 2 verschoben (2026-07-04).** Die maßgebliche `raw_transcript` beim Stopp funktioniert; die Chunk-Live-Vorschau (Platzhalter „Hört zu …") ist nur am Gerät baubar/prüfbar und kommt in Phase 2. Die Aufnahme-Wellenform reagiert bereits auf den echten Mikrofon-Pegel, Pause/Fortsetzen funktioniert.
- **Markiere Unfertiges mit `// TODO`.** Jede bewusst offene Stelle — Platzhalter, Stub, verkürzte Phase-1-Logik, aus dem [Design-Mockup](Stimme.dc.html) vorgezogene, aber noch nicht funktionale UI — bekommt im Code ein `// TODO(phaseN): kurze Info, was noch zu tun ist`. So bleibt sichtbar, was noch vervollständigt werden muss; keine stille Lücke. **Design-Fidelity-Prinzip:** Fehlende Mockup-Elemente werden lieber als klar erkennbarer Platzhalter (mit TODO) gezeigt als weggelassen — aber ein Platzhalter darf nie so tun, als funktioniere er (z. B. kein „beschränken"-Chip, der nicht beschränkt). Vor jedem Commit lohnt ein `rg "TODO\("` als Rest-Liste.
- **Build IMMER mit injiziertem Zeitstempel bauen.** Der APK-Build läuft mit `flutter build apk --release "--dart-define=DISPONERE_BUILD_TIME=$(Get-Date -Format 'yyyy-MM-dd HH:mm')"`. Der Wert landet als `kBuildTime` einkompiliert im Binary, erscheint auf der Startseite (`_BuildBadge`) und im Startup-Log (`logBuildTag`). Zweck: Das Gerät zeigt provably den ECHTEN Build — ein alter Zeitstempel bedeutet alter Build (eine reine UI-Änderung kann ihn ohne Rebuild nicht fälschen). Ohne den Define ist der Fallback `dev`. Zusätzlich bei relevanten Änderungen `kBuildTag` (Etikett in [lib/core/diagnostics.dart](lib/core/diagnostics.dart)) hochzählen und **nach jedem Build die Nummer melden**, damit der Nutzer abgleichen kann.

---

## Phasenplan

| Phase | Ziel | Status |
|---|---|---|
| **Phase 0 — Vorbereitung** | Vier Modell-Spikes (alle ✓ auf S9/Android 10), Entscheidungen getroffen (sherpa_onnx, Qwen, **e5/ONNX** — Spike mit e5-small, in Phase 1 auf e5-base hochskaliert, Single-Label, Auto-Key), Flutter-Gerüst steht | **✅ abgeschlossen** |
| **Phase 1 — Lokaler MVP** | Vollständige Kette reden → transkribieren → bereinigen → sortieren → farbige Timeline, on-device, verschlüsselt, kein Sync | **✅ abgeschlossen & abgenommen** (2026-07-08, [Qualitätsprüfung](docs/phase1/Qualitaetspruefung_Phase1.md) am Gerät bestanden; Snapshot: [Übergabe Phase 2](docs/phase2/Uebergabe_Phase2.md)) |
| **Phase 2 — Multi-Device + E2EE** | PowerSync-Sync, libsodium-E2EE vor Sync, Schlüssel-/Recovery-UX, Gerätekopplung per QR. **Plus voller Edit-Modus** (Text editieren, Wort-/Phrasen-Markierung pro Kategorie, Kategorie-Korrektur, Markdown-Ansicht/Export, Aufgaben-Tab) und **Live-Transkript** (Pseudo-Live, chunked Whisper) — beide aus Phase 1 herausgehalten. | **← wir sind hier.** Geräte-Unabhängiges ist vorgezogen & fertig: **Edit-Modus** (Text/Wort-Markierung/Kategorie-Korrektur/Regen-Summary), **Aufgaben-Tab**, **Kategorien+Unterkategorien**, **Live-Transkript** (Silence-segmentiert, am Gerät abgenommen), **Mehrsprachigkeit** (6 Sprachen de/en/es/fr/it/pt — EINE Settings-Auswahl steuert UI (gen_l10n/ARB) und Pipeline (`LanguageConfig`, `recordings.language`, Seed-Sprache persistiert); Deutsch byte-identisch). **Pipeline mehrsprachig stabilisiert** (Build `.37`): Klassifikation **nativ pro Sprache** (behebt non-de-Über-Ablehnung), Auto-Aufgaben **universell** via LLM (de-Regex `.78` entfernt), Sprach-Tests über alle 6 Configs; [Plan](docs/phase2/Mehrsprachigkeit_Plan.md). **E2EE-Fundament AP-0…AP-2** (Build `.44`): **AP-0** echte `user_id` (UUID v4, Secure Storage, `currentUserIdProvider`) ersetzt `'local'` überall + Bestands-Migration (`migrateLocalUserId`, geräteverifiziert); **AP-1** Crypto-Layer (libsodium `sodium_libs`, `KeyManager`/`ContentCipher`, Passphrase→KEK→DEK, geräteverifiziert); **AP-2** E2EE-Grenze (`EncryptedJournalRepository`-Decorator, isoliert gebaut — **noch nicht live**). **Markdown-Export** (`.44`): Eintrag → `.md` über System-Teilen-Sheet (`share_plus`) = Edit-Modus komplett. **Account-Modell** entschieden: local-first, optional, erst bei AP-3. **AP-3 Backend ✅ geplant + self-host-Bundle gebaut** (2026-07-14, `self-host/`: Docker-Compose Postgres+GoTrue+PostgREST+PowerSync+Caddy, EU, E-Mail-Magic-Link — Provisionierung durch den Nutzer offen). **AP-4-Client-Gerüst ✅ vorgebaut** (2026-07-15, `lib/data/sync/supabase_connector.dart` + `SyncConfig`-Guard, `connect()` noch nicht live). Danach viel UI-Politur ohne Server-Bezug: **Ladeprozess minimieren** (Verarbeiten/Ergebnis wegtippbar, Pipeline läuft in `activeJobProvider` weiter), **Queue** (mehrere Aufnahmen nacheinander statt Überschreiben), **Journal-Mehrfachauswahl** (Sammel-Löschen/-Teilen), app-weites Press-Feedback. **Offen:** AP-4 live schalten + Bestands-Migration Klartext→Chiffrat, AP-5 Recovery/Unlock-UX, AP-6 QR-Kopplung, Feinkalibrierung je Sprache (Phase 3). Stand & Reihenfolge: [Übergabe Phase 2](docs/phase2/Uebergabe_Phase2.md), Tagesstand: [STATUS.md](docs/STATUS.md) |
| **Phase 3 — Self-Host + Store** | Dockerisierter self-hosted PowerSync, Accounts/Auth, Billing, App-Store-Listings | — |
| **Phase 4 — Confidential Cloud** | Server-KI in attestierter Enklave für schwache Geräte (optional, nach Marktvalidierung) | — |

Definition of Done Phase 1: reden → sortierte, farbige Timeline auf einem Gerät, Rohtranskript einsehbar, alles verschlüsselt offline. **Kategorie-Korrektur wandert in den Phase-2-Bearbeiten-Modus** (entschieden 2026-07-04) — in Phase 1 gibt es nur Anzeige/Hervorhebung (Tag antippen → Stellen pulsieren), kein Ändern. „Auf Kategorie beschränken" (Aufnahme auf eine Kategorie festlegen) ist als Ersatz-Steuerung in Phase 1 vorhanden.

> **Phase-0-Notiz:** Klassifikation läuft über Embeddings (**e5-base**/ONNX), **nicht**
> EmbeddingGemma/LiteRT — dessen Prebuilt verlangte Android 12+. Seit der Floor auf
> Android 12+ angehoben ist (2026-06-27), schließt das EmbeddingGemma nicht mehr per
> OS-Floor aus; **e5 bleibt trotzdem** (MIT, läuft auf allen Geräten inkl. sub-Floor
> fürs Tiering, Spike-Fehler waren Beschreibungs-, kein Modellproblem). Der Phase-0-Spike
> nutzte e5-small; in Phase 1 auf **e5-base** hochskaliert (small zu schwach, large
> gemessen schlechter). Begründung, Spike-Ergebnisse und die native
> `libonnxruntime.so`-Auflösung: siehe [docs/konzept/Spike-Ergebnisse_Phase0.md](docs/konzept/Spike-Ergebnisse_Phase0.md).

---

## Detail-Dokumentation

Übersicht & Ordnerstruktur: [docs/README.md](docs/README.md). Kurz: `docs/STATUS.md` (Arbeitsstand),
`docs/konzept/` (Warum), `docs/phase1/` & `docs/phase2/` (Umsetzung), `docs/design/` (UI).

- [docs/STATUS.md](docs/STATUS.md) — **lebender Arbeitsstand** (bewusst ≤ 1 Bildschirm): aktueller Build/Test-Stand, wo wir stehen, nächster Schritt, bekannte offene Punkte. Der schnelle „wo stehen wir gerade"-Blick; wird pro Session fortgeschrieben. Vollständiges Änderungsprotokoll: [docs/phase2/Verlauf_Phase2.md](docs/phase2/Verlauf_Phase2.md) (Phase 2) bzw. [docs/phase1/Verlauf_Phase1.md](docs/phase1/Verlauf_Phase1.md)
- [docs/App-Durchlaeufe.md](docs/App-Durchlaeufe.md) — **Verhaltens-Überblick der ganzen App**: was passiert wann, was wird wann gespeichert (Aufnahme→Notiz, Bearbeiten, Aufgaben, Lösch-Kaskaden, Absturz/Recovery). Der schnelle „wie verhält sich das eigentlich"-Blick
- [docs/konzept/Sicherheits-Register.md](docs/konzept/Sicherheits-Register.md) — **alleinige Quelle für bewusste Klartext-Ausnahmen**: je Eintrag Risiko, Entscheidung und Fälligkeits-Gate („vor AP-4" / „vor Store"). Vor jedem Gate durchgehen; neue Ausnahme = neuer Eintrag
- [docs/Test-Suite.md](docs/Test-Suite.md) — Übersicht Host-Tests vs. PC-Real-Suite (echtes e5 + Ollama): was getestet wird, was auf dem PC installiert ist. Details: [test/README.md](test/README.md)
- [docs/Tooling-Setup.md](docs/Tooling-Setup.md) — PC-seitige Build-Toolchain (Flutter/Android SDK/NDK, CMake, JDK, Gradle, Ollama): was wofür gebraucht wird, was Cache ist und gefahrlos gelöscht werden kann
- [docs/konzept/Konzept_KI-Sprachtagebuch_Plan.md](docs/konzept/Konzept_KI-Sprachtagebuch_Plan.md) — Produktprinzipien, Architektur, Betriebsmodi, Datenschutzkonzept, Kategorien, Risiken, offene Entscheidungen
- [docs/konzept/Pipeline-Kontrakt.md](docs/konzept/Pipeline-Kontrakt.md) — **Pipeline-Kontrakt**: Zielbild pro Stufe (Aufnahme → Transkription → Cleanup → Klassifizierung → Zusammenfassung), was erlaubt/verboten ist. Der Prüfmaßstab bei Qualitätsproblemen; bei Pipeline-Arbeit zuerst lesen
- [docs/phase1/Implementierung_Phase0-1_Lokaler-MVP.md](docs/phase1/Implementierung_Phase0-1_Lokaler-MVP.md) — Vollständiger Implementierungs-Leitfaden für Phase 0 & 1: Spike-Anleitung, Ordnerstruktur, Datenmodell, DB-Setup, Pipeline-Code, UI-Screens, Tests, Definition of Done
- [docs/phase2/Implementierung_Phase2_MultiDevice-E2EE.md](docs/phase2/Implementierung_Phase2_MultiDevice-E2EE.md) — **Implementierungsplan Phase 2**: Multi-Device-Sync (PowerSync `connect`), app-seitige E2EE vor Sync (Schlüssel-Hierarchie DB-Key/DEK/KEK, Argon2id/libsodium), Recovery-UX, QR-Gerätekopplung, voller Edit-Modus. Arbeitspakete, Datenmodell-Änderungen, Stolperfallen, DoD
- [docs/phase2/AP3-Backend-Plan.md](docs/phase2/AP3-Backend-Plan.md) — **AP-3-Bauplan**: voll self-hosted Backend (Postgres+GoTrue+PostgREST+PowerSync, EU), E-Mail-Magic-Link, DDL/Sync-Rules/Runbook; Bundle liegt fertig unter `self-host/`
- [docs/phase2/Mehrsprachigkeit_Plan.md](docs/phase2/Mehrsprachigkeit_Plan.md) — **Mehrsprachen-Umbauplan** (Phase 2/3): alle Modelle sind mehrsprachig, Deutsch sitzt an ~7 Config-/Daten-Stellen (Whisper-Flag, Prompts, e5-Prototypen, Aufgaben-Regex, Füllwörter). Umbau = `language`-Achse (Settings-Sprachauswahl + `recordings.language`) + diese Stellen sprach-abhängig; Aufgaben-Regex ist der Knackpunkt (→ ggf. LLM-Task-Schritt). Kein Modell-Retraining
- [docs/konzept/Spike-Ergebnisse_Phase0.md](docs/konzept/Spike-Ergebnisse_Phase0.md) — Entscheidungsprotokoll der vier Spikes: Ergebnisse, der EmbeddingGemma→e5-Pivot (Android-12-Floor) und die native `libonnxruntime.so`-Auflösung
- [docs/phase1/Uebergabe_Phase1.md](docs/phase1/Uebergabe_Phase1.md) — **Übergabeprotokoll für den Start von Phase 1**: was steht, was fehlt, Aufgaben in Reihenfolge, Stolperfallen, Verifizieren. Einstieg für eine frische Session
- [docs/phase1/Test-am-Geraet_Guide.md](docs/phase1/Test-am-Geraet_Guide.md) — **Step-by-Step: App aufs Android-Gerät bringen und eine Aufnahme durchtesten**. Die Test-Ringe (Unit → Ollama-Prompt-Werkbank → Classifier real → End-to-End), `adb`/`flutter run`, Logs mitlesen, Troubleshooting
- [docs/phase1/Qualitaetspruefung_Phase1.md](docs/phase1/Qualitaetspruefung_Phase1.md) — **Abnahme-Plan Phase 1**: die ausgiebige Geräte-Qualitätsprüfung vor Phasen-Abschluss (Gold-Set-Lauf, End-to-End-Aufnahmen, Abnahmekriterien/DoD-Checkliste, bekannte offene Punkte, Sign-off)
- [docs/design/Design-Parity.md](docs/design/Design-Parity.md) — **Design-Abgleich**: Screen-für-Screen Mockup ([Stimme.dc.html](Stimme.dc.html)) vs. App — umgesetzt/Abweichung/fehlt (mit Grund) + Refactor-Kandidaten. Bei UI-Arbeit fortschreiben

---

## Doku aktuell halten

Damit der Stand nicht wegdriftet, gibt es feste Auslöser, wann welche Doku nachgezogen wird — nicht nach Bauchgefühl:

| Auslöser | Datei nachziehen |
|---|---|
| Aufgabe fertig / Arbeitsstand geändert | [docs/STATUS.md](docs/STATUS.md) — Status, `Letztes Update`-Datum, „Nächster Schritt" |
| Architektur- oder Modell-Entscheidung getroffen | dieses `CLAUDE.md` (Tech-Stack / harte Regeln) + ggf. [docs/konzept/Spike-Ergebnisse_Phase0.md](docs/konzept/Spike-Ergebnisse_Phase0.md) |
| Phase abgeschlossen | neues `docs/phase<N+1>/Uebergabe_Phase<N+1>.md` (Übergabe-Snapshot) |
| **Verschlüsselte Felder geändert** (E2EE-Decorator) | **nur** [docs/phase2/AP3-Backend-Plan.md § 1](docs/phase2/AP3-Backend-Plan.md) — alle anderen verweisen dorthin |
| **Neue bewusste Klartext-Ausnahme** | **nur** [docs/konzept/Sicherheits-Register.md](docs/konzept/Sicherheits-Register.md) — mit Risiko, Entscheidung, **Gate** |
| **Build fertig** (`kBuildTag` hochgezählt) | **nur** [docs/phase2/Verlauf_Phase2.md](docs/phase2/Verlauf_Phase2.md) — der Quelltext führt keine Historie mehr |
| **Neue Datei unter `docs/`** | [docs/README.md](docs/README.md) **und** die Liste in diesem `CLAUDE.md` — beide, sonst laufen sie auseinander |

### Eine Aussage, eine besitzende Datei

Der Drift, den dieser Aufräum-Schnitt (`.89`) beseitigt hat, entstand nicht durch
Nachlässigkeit, sondern durch **doppelte Führung**: dieselbe Feldliste stand in zwei
Dateien, die Build-Historie in Quelltext *und* Verlauf, die Verbose-Warnung in
STATUS *und* Verlauf. Sobald eine Angabe zwei Heimatorte hat, driftet sie.

**Regel:** Jede Tatsache — Feldliste, Build-Spanne, Datei-Inventar, Messwert — hat
**genau eine** besitzende Datei (Tabelle oben). Andere Dokumente **verlinken**,
statt zu wiederholen. Wiederholung nur, wo sie ausdrücklich als Zusammenfassung
gekennzeichnet ist (z. B. STATUS als Ein-Bildschirm-Überblick).

Beim Schreiben also nicht fragen „wo passt das auch noch rein", sondern „**wem
gehört diese Aussage**" — und überall sonst darauf verweisen.

**Recap-Kontrollpunkt:** Sagt der Nutzer „Recap" oder „Wo stehen wir?", liest Claude `docs/STATUS.md` + `git status`/`git log`, fasst aktuellen Stand und offene TODOs zusammen und meldet, ob laut Tabelle oben ein Doku-Update fällig ist. So gibt es einen bewussten, wiederholbaren Punkt, an dem man Stand prüft und die Doku bündig nachzieht.

---

## Arbeitskonzept: `docs/` vs. OpenSpec

Seit `.89` liegt neben `docs/` ein zweites Werkzeug im Repo: **OpenSpec**
(`openspec/`, per `/opsx:*`). Beide haben getrennte Zuständigkeiten — wer sie
vermischt, erzeugt genau den Drift, den der Abschnitt oben abschafft.

| | `docs/` | OpenSpec (`openspec/`) |
|---|---|---|
| Besitzt | das **Warum**, die **Historie**, das **Betriebswissen** | den **Verhaltens-Kontrakt** einer **geplanten** Änderung |
| Zeitform | beschreibt, was **ist** und **war** | beschreibt, was **werden soll** |
| Lebensdauer | wächst dauerhaft mit | Change wird umgesetzt → Specs wandern in die Baseline → Change wird archiviert |
| Beispiel | „Die Klassifikation läuft nativ pro Sprache, weil die Neutral-Referenz sonst gewinnt" (Verlauf/Konzept) | „Kategorie-Namen MUST verschlüsselt auf dem Server liegen" (`specs/…/spec.md`) |

**Praktisch:**

- Eine geplante Verhaltensänderung → `/opsx:propose` (Proposal, Design, Specs,
  Tasks), umsetzen mit `/opsx:apply`. `docs/` wird **beim Abschluss** nachgezogen
  (STATUS + Verlauf), nicht parallel mitgeschrieben.
- Ein Befund, eine Messung, eine verworfene Sackgasse → direkt nach `docs/`.
- **Der [Pipeline-Kontrakt](docs/konzept/Pipeline-Kontrakt.md) bleibt, wo er ist.**
  Er beschreibt eine bestehende, abgenommene Fähigkeit; ihn nach OpenSpec zu
  kopieren wäre eine Doppelquelle ohne Gegenwert.
- **Die Spec-Baseline (`openspec/specs/`) wächst inkrementell.** Die bestehende App
  wird **nicht** rückwirkend spezifiziert — das wäre eine aus dem Code
  abgeschriebene Spec, die nichts absichert. Nach jedem abgenommenen Change:
  `/opsx:sync`, dann archivieren.

### Was „grün" heißt

Vor jedem Commit — und identisch in [.github/workflows/ci.yml](.github/workflows/ci.yml),
damit „läuft bei mir" nie die Grundlage einer Abnahme ist:

```powershell
flutter analyze          # ohne Befund
flutter test             # Host-Suite grün (Crypto-Tests überspringen sich am Host selbst)
rg "TODO\("              # gesichtet — kein TODO trägt die gerade laufende Phase
```

Dazu: `kBuildTag` bei relevanten Änderungen hochzählen und **nach jedem Build die
Nummer melden**. Die CI prüft zusätzlich die Sicherheits-Merkmale aus
`openspec/specs/geraete-datensicherheit/` (Backup-Ausschluss), damit sie nicht still
zurückfallen.

# KI-Sprachtagebuch — Konzept & Vor-Implementierungs-Plan

> **Status:** Planungsphase (vor der Implementierung). Dieses Dokument beschreibt *was* gebaut wird, *womit*, und *welche Schritte vor dem ersten Code* nötig sind. Es enthält bewusst **keine** Implementierungs-Schritte (kein Code, keine Funktionsdetails).
> **Gewählte Strategie:** Plan A — Flutter, lokal-zuerst, mit sync-fähigem Fundament.
>
> **Aktualisierung (2026-07-03):** Planungsdoku aus der Vor-Implementierungsphase.
> Umgesetzte Modelle weichen von den hier genannten Kandidaten ab: STT **Whisper
> small**, Cleanup **Qwen 2.5 1.5B**, Embeddings **intfloat/multilingual-e5-base**
> (ONNX int8; nicht e5-small — small zu schwach, large gemessen schlechter).
> Aktueller Stand: [STATUS.md](../STATUS.md) · Tech-Stack: [../CLAUDE.md](../../CLAUDE.md).

---

## 1. Überblick — worum es geht

Ein **Tagebuch zum Reden statt Schreiben**. Der Nutzer redet frei drauflos; das Tool hört zu, transkribiert das Gesagte, bereinigt es zu lesbarem Text und **sortiert** es automatisch in farblich gekennzeichnete Lebensbereiche (z. B. mentale Gesundheit, Beruf, Familie). Die KI **ordnet nur — sie interpretiert, bewertet, coacht oder therapiert nicht**.

Der entscheidende Unterschied zu bestehenden KI-Tagebüchern: **Die Verarbeitung passiert auf dem Gerät selbst, die Daten verlassen es nur verschlüsselt.** Kein Server liest je den Inhalt. Genau das Bild aus der ursprünglichen Werbeidee — die „massive Mauer" statt der durchsichtigen Wand — ist hier reale Architektur, kein Versprechen.

**Der Kern-Loop:**

```
Reden  →  Transkribieren  →  Bereinigen + Segmentieren  →  Sortieren  →  Speichern  →  Anzeigen
(Audio)   (Whisper, lokal)   (kleines LLM, lokal)          (Embeddings)  (verschlüsselt)  (farbige Timeline,
                                                                                           live nachvollziehbar)
```

---

## 2. Produktprinzipien (nicht verhandelbar)

1. **Nur sortieren, nicht interpretieren.** Die KI fügt keine Meinung, keine Deutung, keinen Rat hinzu. Cleanup heißt: Füllwörter raus, Grammatik/Satzzeichen, in Themen gegliedert — Wortlaut so nah wie möglich am Original.
2. **Datenschutz durch Architektur.** Verarbeitung on-device, Speicher verschlüsselt, Sync nur als Chiffrat. Der Betreiber *kann* technisch nicht mitlesen.
3. **Transparenz / Nachvollziehbarkeit.** Der Nutzer sieht live, wie einsortiert wird, kann jede Zuordnung korrigieren und jederzeit das Original-Transkript einsehen. Kein „fremdes Dokument" am Ende.
4. **Wahlfreiheit.** Drei Betriebsmodi (siehe §4), vom maximal-privaten On-Device bis zum bequemen Sync — der Nutzer entscheidet.
5. **Lokal-zuerst.** Die App funktioniert vollständig offline auf einem Gerät; Sync ist additiv, nicht Voraussetzung.

---

## 3. Architektur von oben

### Die Verarbeitungskette (gilt in allen Modi)

| Stufe | Aufgabe | Warum getrennt |
|---|---|---|
| **1. Aufnahme** | Freies Reden, Push-to-talk oder durchgehend | — |
| **2. Transkription** | Audio → Rohtext (lokal) | Sprache zu Text, offline |
| **3. Cleanup + Strukturierung** | Rohtext → **ein zusammenhängender** bereinigter Fließtext + kurze Stichpunkte + thematische Segmente (kleines LLM). **Nicht** in mehrere Notizen splitten — eine Aufnahme bleibt ein Eintrag-Paket. | Enge, klar definierte Aufgabe → kleine Modelle reichen; macht die Sortierung präzise |
| **4. Sortierung** | Jedes Segment → Kategorie + Farbe (Embeddings) → Inline-Färbung im Fließtext + Kategorie-Tags des Eintrags | Misst Ähnlichkeit, interpretiert nicht; winzig, schnell, konsistent; liefert Confidence-Wert gratis |
| **5. Speicher** | Verschlüsselt lokal ablegen | Daten-Kronjuwel schützen |
| **6. Anzeige** | Farbige Timeline, Live-Einordnung, Korrektur-Möglichkeit | Transparenz-Prinzip |

**Warum LLM *und* Embeddings:** Das kleine LLM kann bereinigen und in Aussagen aufteilen (das können Embeddings nicht). Die Embeddings ordnen die sauberen Aussagen zu (das ist deterministischer und billiger als ein LLM-Sortierschritt und passt philosophisch zu „nur sortieren"). Jede Nutzer-Korrektur einer Zuordnung ist ein gelabeltes Beispiel → spätere On-Device-Personalisierung möglich, ohne dass Daten das Gerät verlassen.

### Die drei Betriebsmodi

| Modus | Für wen | Privatsphäre | Geräte | Status im Plan |
|---|---|---|---|---|
| **On-Device** | moderne Geräte | maximal, offline | leistungsfähige | **Standard ab Phase 1** |
| **Self-Host** | Enthusiasten | maximal, eigene Kontrolle | beliebig (eigener Server) | Phase 3 |
| **Confidential Cloud** | Massenmarkt / schwache Geräte | stark, nicht absolut | jedes Gerät | optional, Phase 4 |

---

## 4. Tool-Stack (exakt benannt)

| Schicht | Tool (exakter Name) | Funktion | Lizenz / Hinweis |
|---|---|---|---|
| **App-Framework** | **Flutter** (Dart) | Eine Codebasis für iOS, Android, Windows, macOS, Linux | BSD, kostenlos |
| **Transkription (on-device)** | **`sherpa_onnx`** (cross-platform: iOS, Android, Windows, macOS, Linux) + **`flutter_whisper_kit`** (iOS/macOS, Apple-Hardware-Beschleunigung, hinter `TranscriptionService`-Interface) | Offline-Speech-to-Text, 99 Sprachen, für Deutsch fine-tunebar | MIT; Modellwahl im Spike (§8 A.1) |
| **On-Device-LLM via OS** | **`flutter_local_ai`** | Nutzt native OS-Modelle: **Apple Foundation Models** (iOS 26+), **Gemini Nano** über **Android AICore / ML Kit GenAI**, **Windows AI Foundry** | Null Modell-Download; nur auf fähigen Geräten verfügbar |
| **On-Device-LLM gebündelt (Fallback)** | **`flutter_gemma`** | Läuft kleine LLMs lokal: **Gemma 3 270M/1B**, **Qwen3 0.6B**, **Qwen 2.5**, **Phi-4 Mini**, **SmolLM 135M**; inkl. Embeddings + On-Device-RAG | Modell-Lizenzen prüfen (Gemma-Terms, Qwen); Desktop braucht `.litertlm`-Format |
| **Embeddings (Sortierung)** | **`intfloat/multilingual-e5-small`** (ONNX int8, ~113 MB, 94 Sprachen) **oder** **EmbeddingGemma** via `flutter_gemma` | Text → Vektor für Kategorie-Zuordnung | e5: **MIT, kommerziell frei** |
| **Embedding-Runtime** | **ONNX Runtime** (Flutter-Binding) — entfällt, wenn `flutter_gemma` die Embeddings übernimmt | Führt das Embedding-Modell aus | — |
| **Vektorsuche (on-device)** | **SQLite + HNSW** (in `flutter_gemma` enthalten) **oder** **ObjectBox** (Flutter-SDK, HNSW) | Semantische Suche / Nearest-Category | — |
| **Lokaler Speicher** | **SQLite** mit **SQLCipher** (256-bit AES at-rest) | Verschlüsselte lokale Datenbank | über PowerSync integriert |
| **Sync-Engine** | **PowerSync** (`powersync`-Package, Flutter) | Sync SQLite ↔ Backend; SQLCipher-Verschlüsselung eingebaut (`EncryptionOptions`); **self-hostbar** (`powersync-service`, Docker) | Backend: Postgres/MongoDB/MySQL |
| **E2EE über Netz** | **libsodium** (Dart: `sodium_libs`), Schlüsselableitung **Argon2id** | Inhalte werden *vor* dem Sync verschlüsselt; Server speichert nur Chiffrat | App-seitiges E2EE-Muster |
| **Referenz / Studie** | **`edge-veda`** (GitHub) | Fertige „Voice Journal"-Demo (aufnehmen → transkribieren → zusammenfassen → semantisch suchen, komplett on-device, auf llama.cpp + whisper.cpp) | Als Orientierung, nicht als Abhängigkeit |

**Modell-Strategie (gestuft):** Native OS-KI (`flutter_local_ai`) nutzen, wo verfügbar → kein App-Bloat. Auf älteren/nicht unterstützten Geräten Fallback auf ein kleines gebündeltes Modell (`flutter_gemma`). Für konsistente Sortierung über alle Geräte ggf. überall dasselbe kleine eigene Modell statt Mischbetrieb — Entscheidung nach Spike (§7).

---

## 5. Datenschutz- & Sicherheitskonzept

- **At-rest:** Lokale DB mit SQLCipher (AES-256), Schlüssel aus Nutzer-Passphrase via Argon2id abgeleitet, nie im Klartext gespeichert.
- **In-transit / E2EE:** Inhalte werden client-seitig mit libsodium verschlüsselt, *bevor* PowerSync sie synchronisiert. Der Sync-Server (gehostet oder self-hosted) sieht ausschließlich Chiffrat → Zero-Knowledge.
- **Kein Egress in der Verarbeitung:** Transkription und KI laufen on-device. Keine Cloud-LLM-Calls, keine Telemetrie in den ML-Bibliotheken.
- **Self-Host-Option:** Wer maximale Kontrolle will, hostet den PowerSync-Dienst (Docker) selbst und/oder kann die KI auf einen eigenen Endpoint (z. B. Ollama) zeigen lassen.
- **Schlüssel-Wiederherstellung (Phase 2):** Recovery-Key-Flow und Zweitgerät-Kopplung per QR-Code. In Phase 1 generiert die App einen zufälligen DB-Schlüssel (flutter_secure_storage) ohne Recovery-Flow — kein Passphrasen-Dialog, kein Backup-Key. Der Nutzer wird beim Onboarding klar darüber informiert.
- **Original behalten:** Rohtranskript wird mitgespeichert und ist per Toggle einsehbar (Transparenz-Prinzip).

---

## 6. Kategorien & Farben

- **Datengetrieben, nicht hartkodiert.** Kategorien und Farben sind konfigurierbare Daten, kein fester Code. Die Farbzuordnung macht die App-Logik, nicht die KI — so bleibt sie nachvollziehbar.
- **Beispiel-Startschema (v1):** mentale Gesundheit (rosa), Beruf/Arbeit (blau), Familie (grün), Beziehungen (violett), Körper/Gesundheit (türkis), Finanzen (gelb), Alltag/Sonstiges (grau).
- **Mehrdeutige Aussagen:** Bei knappem Confidence-Wert (Top-2-Kategorien nah beieinander) wird dem Nutzer die Zuordnung kurz zur Bestätigung vorgelegt, statt zu raten.
- **Entschieden: Single-Label** für Phase 1 (eine Aussage, eine Kategorie). Das Schema ist auf ein `statement_categories`-Join-Table erweiterbar, ohne bestehende Daten zu brechen.

---

## 7. Kipppunkte beim Laien — und wie der Plan sie adressiert

| Kipppunkt | Risiko | Maßnahme |
|---|---|---|
| **Modell-Verfügbarkeit** | Native OS-KI nur auf neuen Geräten (iOS 26+, AICore-Androids) | Gestufte Strategie: OS-Modell wo möglich, sonst gebündeltes Kleinstmodell |
| **Performance** | Inferenz auf schwachem Handy langsam/heiß | „Nur sortieren" erlaubt **sehr kleine Modelle**; Cleanup-LLM hat engen Job; Embeddings sind winzig |
| **Speicher / App-Größe** | Gebündeltes Modell = großer Download | OS-Modelle (0 MB) bevorzugen; Embedding int8 nur ~113 MB; Audio nach Transkription optional verwerfen |
| **Akku/Hitze** | täglicher Verbrauch | kleine Modelle, Verarbeitung im Vordergrund, nicht im Hintergrund-Dauerlauf |
| **E2EE-Schlüssel-UX** | Passphrase vergessen → Totalverlust | Phase 1: kein Recovery, beim Onboarding klar kommunizieren. Phase 2: Recovery-Key beim Setup; QR-Kopplung idiotensicher. |
| **Geräte-Inkonsistenz** | iPhone sortiert anders als Android | Wenn Konsistenz > Eleganz: überall dasselbe eigene Kleinmodell |
| **Zielgruppen-Sprache** | freies, „zusammengewürfeltes" Reden ist für Transkription/Modell schwer | Deutsch-Transkriptions-Spike + faithfulness-Test des Cleanup-Prompts (§ unten) |

---

## 8. Phase 0 — Vor-Implementierung (der eigentliche Fokus)

**Bevor die erste Zeile Produktcode entsteht, müssen diese Punkte geklärt, getestet oder aufgesetzt sein.**

### A) Technische Spikes (Machbarkeit de-risken — kleine Wegwerf-Prototypen)

1. **Deutsch-Transkriptions-Spike:** `sherpa_onnx` (cross-platform, ggf. deutsch-fine-tuned Modell) und `flutter_whisper_kit` (iOS/macOS, Apple WhisperKit) an *echtem, frei gesprochenem* Genuschel auf einem Mittelklasse-Handy. Messen: Wortfehlerrate, Latenz, Akku. → `sherpa_onnx` als Primär-Implementierung; `flutter_whisper_kit` als optionaler iOS/macOS-Pfad; Modellgröße festlegen.
2. **Cleanup-/Segmentierungs-Spike:** Das „nur bereinigen, segmentieren, nicht interpretieren"-Prompt auf (a) `flutter_local_ai` (Gemini Nano / Apple FM) und (b) einem gebündelten Kleinmodell (Gemma 3 1B / Qwen3 0.6B via `flutter_gemma`). Prüfen: Bleibt der Wortlaut treu? Wird sinnvoll segmentiert? → Entscheidung Cleanup-Modell.
3. **Sortier-Spike:** `multilingual-e5-small` (Zero-Shot-Ähnlichkeit) vs. EmbeddingGemma vs. Kleinmodell-Klassifikation an einem hand-gelabelten Satz deutscher Tagebuch-Aussagen. Messen: Treffergenauigkeit. → Entscheidung Embeddings vs. LLM für Schritt 4.
4. **Geräte-Matrix:** Min-Spezifikation festlegen; End-to-End-Latenz/Speicher auf einem schwachen Android, einem mittleren iPhone und dem PC messen.

### B) Festzulegende Entscheidungen

- **Kategorien-Schema v1** (Set + Farben). Multi-Label: entschieden — Single-Label für Phase 1.
- **Audio-Aufbewahrung:** behalten oder nach Transkription verwerfen? (Speicherbudget)
- **Mindest-Geräteanforderung** + Fallback-Strategie (OS-Modell vs. gebündelt).
- **Schlüssel- & Recovery-UX** im Detail (Recovery-Key, Zweitgerät-Kopplung).
- **Datenmodell — sync-fähig von Tag 1:** UUIDs statt Auto-Increment, klare Verschlüsselungsgrenze (was wird verschlüsselt), `user_id`-Feld vorgesehen (jetzt Default). So wird Sync später additiv.
- **Geschäftsmodell** (Business-Entscheidung, nicht technisch): z. B. Self-Host gratis + bezahlter Sync, einmalig vs. Abo. Beeinflusst, ab wann Accounts/Billing nötig sind.

### C) Rechtliches / Stores

- **DSGVO:** Auch wenn lokal — die Self-Host-/Cloud-Tiers verarbeiten besonders sensible personenbezogene Daten. Datenschutzerklärung, ggf. AV-Vertrag (DPA), Datenkategorien-Deklaration für App Store / Play Store.
- **Modell-Lizenzen prüfen:** e5-small (MIT ✓), Gemma (Gemma-Terms), Qwen (Lizenz prüfen), Whisper (MIT ✓).
- **Entwickler-Accounts:** Apple Developer Program, Google Play Console.

### D) Setup / Infrastruktur

- Repo + CI; Flutter-Projektgerüst; Entscheidung gehosteter vs. self-hosted PowerSync für die spätere Phase.
- **UX-Wireframe der Live-Sortier-Visualisierung** (das Transparenz-Kernfeature) — *vor* dem Bau skizzieren, da es das Alleinstellungsmerkmal trägt.

---

## 9. Roadmap (Plan A — Meilensteine, nicht Code-Schritte)

| Phase | Liefergegenstand | Voraussetzung |
|---|---|---|
| **Phase 0 — Vorbereitung** | Spikes abgeschlossen, Entscheidungen aus §8 getroffen, Datenmodell sync-fähig entworfen | — |
| **Phase 1 — Lokaler MVP (1 Gerät)** | Kompletter Loop (reden → transkribieren → bereinigen → sortieren → farbige Timeline) auf einem Gerät, lokal & verschlüsselt (SQLCipher), **kein Sync**. Ziel: Kernerlebnis validieren | Phase 0 |
| **Phase 2 — Multi-Device + E2EE** | PowerSync-Sync, app-seitige Inhalts-Verschlüsselung (libsodium), Schlüssel-/Recovery-UX, Gerätekopplung | Phase 1 validiert |
| **Phase 3 — Self-Host + Verkaufbarkeit** | Dockerisierter self-hosted PowerSync, optionaler eigener LLM-Endpoint, Accounts/Auth für gehosteten Tier, Billing, Store-Listings | Phase 2 |
| **Phase 4 — Confidential Cloud (optional)** | Server-KI in attestierter Enklave für schwache Geräte (Massenmarkt-Hebel) | nach Marktvalidierung |

---

## 10. Offene Entscheidungen / dokumentierte Risiken

- **E2EE-Ansatz:** PowerSync liefert at-rest-Verschlüsselung eingebaut; echtes Zero-Knowledge-E2EE ist hier app-seitig (Inhalte vor Sync verschlüsseln). Das ist ein etabliertes, aber selbst zu implementierendes Muster. *Alternative, falls native Zero-Knowledge-E2EE höher gewichtet wird als die On-Device-KI-Abdeckung: TypeScript/React-Native-Stack mit Evolu oder Jazz — wurde zugunsten der KI-Story verworfen, bleibt aber als dokumentierte Option.*
- **Modellwahl** (Transkription, Cleanup, Embeddings) ist bis zu den Spikes (§8 A) offen.
- **Deutsch-Qualität bei freiem Reden** ist das größte inhaltliche Risiko und wird in Phase 0 zuerst getestet.
- **Geräte-Inkonsistenz** zwischen OS-Modellen muss gegen App-Größe abgewogen werden.
- **`flutter_local_ai`-Einschränkungen (bekannte Risiken):**
  - *Windows (AI Foundry):* Strukturierter JSON-Output wird nicht unterstützt → Cleanup-Prompt fällt auf Windows *immer* auf `flutter_gemma` zurück.
  - *Android:* Gemini Nano über AICore ist auf entsperrtem Bootloader (Entwickler-Gerät) nicht verfügbar. Spike 2 zwingend auf einem Consumer-Android (Bootloader gesperrt) durchführen.

---

## Verifikationsnotiz

Die genannten Tools wurden im Juni 2026 gegen aktuelle Quellen (pub.dev, GitHub, Hersteller-Docs) geprüft und korrigiert: `flutter_gemma`, `flutter_local_ai`, **`sherpa_onnx`** (ersetzt `whisper_kit` als Cross-Platform-STT), `flutter_whisper_kit` (iOS/macOS-Beschleunigung), PowerSync v2 mit `EncryptionOptions` (ersetzt `PowerSyncSQLCipherOpenFactory`), `intfloat/multilingual-e5-small` (ONNX/MIT) bzw. EmbeddingGemma via `flutter_gemma`, sowie `edge-veda` als Referenz. **Caveat:** Das On-Device-KI- und Local-First-Ökosystem bewegt sich monatlich; Versions-/Verfügbarkeitsangaben (insb. OS-Modell-Geräteanforderungen wie iOS 26+ und Android AICore) sind eine Momentaufnahme und vor Projektstart erneut zu prüfen.

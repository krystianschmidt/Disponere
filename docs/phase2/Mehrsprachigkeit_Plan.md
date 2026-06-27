# Mehrsprachigkeit — Umbauplan (Phase 2/3)

**Status:** Konzept / noch nicht umgesetzt. Festgehalten 2026-07-08.
**Auslöser:** Frage „wie wird das, wenn ich eine andere Sprache hinzufügen will?".
**Nutzer-Vorgabe:** Die Sprache soll **in den Einstellungen** konfigurierbar sein (Sprachauswahl).

---

## Kernaussage

**Kein Modell muss neu trainiert oder getauscht werden.** Alle drei KI-Modelle sind bereits
mehrsprachig:

- **Whisper small** (STT) — mehrsprachig, kann u. a. EN/ES/FR/IT…
- **Qwen 2.5 1.5B** (Cleanup + Summary) — mehrsprachig
- **multilingual-e5-base** (Klassifikation) — explizit mehrsprachig, sogar *cross-lingual*
  (deutsche Prototypen matchen teilweise fremdsprachige Sätze)

Die Modell-Dateien enthalten **nichts Sprachspezifisches** — die Deutsch-Bindung sitzt komplett
in der **Config-/Daten-Schicht** der App. Multi-Language ist also ein **Config-/Daten-Job plus eine
`language`-Achse**, kein KI-Job.

---

## Inventar: wo die Deutsch-Bindung heute sitzt

| # | Stufe | Modell | Deutsch-Bindung in… | Aufwand |
|---|---|---|---|---|
| 1 | STT | Whisper (mehrspr.) | `language: 'de'` hartkodiert — [sherpa_transcription_service.dart:136](../../lib/data/transcription/sherpa_transcription_service.dart#L136) | **klein** |
| 2 | Cleanup | Qwen | deutsches Prompt-Template (`kCleanupPromptTemplate`), „niemals übersetzen" — [gemma_cleanup_service.dart](../../lib/data/cleanup/gemma_cleanup_service.dart) | **mittel** |
| 3 | Zusammenfassung | Qwen | deutsches Prompt-Template (`kSummaryPromptTemplate`) | **mittel** |
| 4 | Klassifikation | e5 | deutsche Prototyp-Sätze in `defaultCategories` ([category.dart:54](../../lib/domain/models/category.dart#L54)) + Neutral-Referenz (`_neutralExamples` in [embedding_classifier.dart](../../lib/data/classifier/embedding_classifier.dart)) | **mittel** |
| 5 | Aufgaben | *kein Modell* | reine deutsche Regex-Marker/Ausschlüsse — [task_extraction.dart](../../lib/core/text/task_extraction.dart) | **groß** |
| 6 | Füllwort-Strip | — | deutsche Wortlisten in `stripFillers` ([gemma_cleanup_service.dart](../../lib/data/cleanup/gemma_cleanup_service.dart)) | **klein** |
| (7) | Satz-Split | — | [text_utils.dart](../../lib/core/text/text_utils.dart) — überwiegend sprach-agnostisch, aber deutsch-getunte Adverb-Listen (Run-on-Split) | **klein** |

Wichtig: Die **Prototyp-Sätze (#4) sind Default in `category.dart`, leben aber in der DB** — sie
werden per `seedDefaultCategories` geseedet und sind pro Nutzer editier-/sync-bar. Die
**Prompts (#2, #3) und die Aufgaben-Regex (#5) sind hart im Dart-Code.**

---

## Ziel-Architektur

### a) Eine `language`-Achse einziehen (fehlt heute komplett)

Das Datenmodell ist sync-fähig (UUID, `updated_at`, `user_id`), hat aber **kein Sprach-Feld**.
Nötig:

1. **Nutzer-Voreinstellung** `preferredLanguage` (z. B. `de`, `en`) — gespeichert wie andere
   Settings, **UI in den Einstellungen** (Sprachauswahl-Dropdown). Das ist der von dir gewünschte
   Steuerpunkt.
2. **`language` pro Aufnahme** (`recordings.language`) — welche Sprache *tatsächlich gesprochen*
   wurde. Default = Nutzer-Voreinstellung; optional Whisper-Auto-Detect (Whisper kann Sprache
   erkennen). Wird gebraucht, damit Cleanup/Classify/Tasks pro Eintrag die richtige Sprach-Config
   ziehen — auch rückwirkend beim erneuten Verarbeiten.
   → Migration: neues Spalten-Feld, Default `de` für Altbestand.

### b) Die 7 Stellen sprach-abhängig machen

| Stufe | Umbau |
|---|---|
| **STT** | `language`-Flag aus dem Aufnahme-Sprachfeld setzen (statt const `'de'`); optional Auto-Detect. |
| **Cleanup/Summary** | Prompt-Templates **pro Sprache** (Map `lang → template`) ODER ein Template mit eingesetzter Zielsprache. Der „niemals übersetzen / antworte auf <Sprache>"-Teil wird parametrisiert. |
| **Klassifikation** | Prototyp-Satz-Sets **pro Sprache** (am besten in der Zielsprache; e5 ist cross-lingual, deutsche Prototypen funktionieren als Fallback teilweise). Neutral-Referenz ebenfalls pro Sprache. Beides Daten → seedbar/editierbar. |
| **Aufgaben** | **Der Knackpunkt.** Entweder komplette Regex-Sätze pro Sprache (viel Handarbeit, pro Sprache neu kalibrieren) **oder** — empfohlen — Umstieg auf einen **LLM-Task-Schritt** (sprach-agnostisch über den Prompt; als Option bereits im Kopf von [task_extraction.dart](../../lib/core/text/task_extraction.dart) vermerkt). Der LLM-Weg löst #5 für *alle* Sprachen auf einen Schlag, kostet aber Laufzeit (+1 LLM-Aufruf) und braucht Guards. |
| **Füllwörter / Satz-Split** | Wortlisten pro Sprache; kleiner Aufwand. |

### c) Sauberer Sitz im Code

Ein zentrales `LanguageConfig` (pro Sprachcode: Whisper-Flag, Cleanup-Prompt, Summary-Prompt,
Prototyp-Set-Referenz, Füllwort-Liste, Task-Strategie). Die Pipeline zieht anhand von
`recording.language` genau eine `LanguageConfig`. So bleibt die Sprach-Logik an **einer** Stelle
statt an 7 verstreut. Die Domain-Interfaces (`TranscriptionService`/`CleanupService`/`Classifier`)
bleiben unangetastet — sie bekommen nur den Sprachcode mit.

---

## Aufwand & Reihenfolge (Vorschlag)

1. **`language`-Achse** (Settings-Auswahl + `recordings.language` + Migration) — Fundament, ohne
   das nichts sprach-abhängig entscheiden kann.
2. **STT + Füllwörter** sprach-abhängig — klein, sofort sichtbar (fremdsprachiges Transkript).
3. **Cleanup/Summary-Prompts** parametrisieren.
4. **Prototyp-Sets** je Sprache (Klassifikation + Neutral).
5. **Aufgaben:** Entscheidung Regex-pro-Sprache **vs.** LLM-Task-Schritt. Bei >1 Zielsprache klar
   LLM-Weg.

Grober Rahmen: 1–4 sind Config-/Daten-Arbeit ohne Modell-Risiko. 5 ist die einzige echte
Design-Entscheidung.

---

## Offene Entscheidungen

- **Sprache pro Aufnahme wählbar oder global?** Empfehlung: global (Settings) als Default, pro
  Aufnahme überschreibbar; optional Whisper-Auto-Detect.
- **Prototypen: übersetzen oder neu schreiben?** e5 cross-lingual erlaubt Start mit deutschen
  Prototypen als Fallback; für Qualität besser muttersprachliche Sätze (am Gold-Set der Zielsprache
  messen — dieselbe `real_suite.py`-Methodik, neues Sprach-Gold-Set).
- **Aufgaben Regex vs. LLM** — die Grundsatzfrage (siehe oben). LLM-Weg macht Mehrsprachigkeit
  „gratis", verschiebt aber Determinismus/Kosten.
- **Gemischte Sprachen in einer Aufnahme** (Code-Switching) — vorerst außen vor; Whisper würde
  die dominante Sprache nehmen.

---

## Bezug zu den harten Regeln

Bleibt vollständig **on-device** (alle Modelle mehrsprachig, kein Cloud-Aufruf) und **verschlüsselt**
— Mehrsprachigkeit ändert an den Architektur-Regeln nichts. Es kommt nur eine Konfigurations-Achse
dazu. Siehe auch [classifier-and-test-harness] (Prototyp-Mechanik) und den
[Pipeline-Kontrakt](../konzept/Pipeline-Kontrakt.md) (die Stufen, die sprach-abhängig werden).

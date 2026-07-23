# App-Durchläufe — Kurzüberblick

> Der schnelle Blick, **was in der App passiert und wann was gespeichert wird** —
> von der Aufnahme bis zum Bearbeiten, Löschen und Absturz. Bewusst knapp;
> Details stehen in [Pipeline-Kontrakt](konzept/Pipeline-Kontrakt.md) und den
> Phasen-Dokumenten. Stand: 2026-07-23 (Build `.77`).

---

## 1. Von der Aufnahme zur Notiz (die Kette)

Reden **oder** Tippen → dieselbe Pipeline (beim Tippen entfällt nur die
Transkription). Jede Stufe kann einzeln fehlschlagen, ohne die vorige zu verlieren.

| Stufe | Was passiert | Notiz-Status |
|---|---|---|
| Aufnahme | Mikro → WAV in `pending_audio` (überlebt Neustart) | *(noch keine Zeile)* |
| Einreihen | **Durabler Anker** wird sofort gespeichert | `transcribing` (Audio) / `cleaning` (Text) |
| Transkribieren | Whisper → Rohtranskript | `transcribing` |
| Bereinigen | Qwen → Fließtext + Segmente | `cleaning` |
| Sortieren | e5 → Kategorie-Textstellen (Statements) | `classifying` |
| Zusammenfassen | Stichpunkte + Titel + Auto-Aufgaben | `summarizing` |
| Fertig verarbeitet | alles gespeichert, **wartet auf Bestätigung** | **`ready`** |
| Bestätigt | „Im Journal speichern" im Ergebnis-Screen | **`done`** → Timeline |

- Eine Aufnahme = **ein Eintrag-Paket** (nie pro Satz eine Notiz).
- Der Ladeschirm ist **wegtippbar** („Minimieren"): die Pipeline läuft in
  `activeJobProvider` weiter, weitere Aufnahmen reihen sich als Queue dahinter
  (es läuft immer **genau eine** gleichzeitig).
- Die **Timeline zeigt nur `done`**. `ready` erscheint als Job-Karte
  („fertig zur Ansicht"), nicht als Timeline-Eintrag.

---

## 2. Wo/wann wird gespeichert?

| Auslöser | Was wird persistiert |
|---|---|
| Aufnahme einreihen | durabler Anker (Recording-Zeile + WAV) |
| Pipeline-Stufen | Rohtranskript → Fließtext/Statements → Summary/Titel/Aufgaben |
| Pipeline-Ende | Status `ready` |
| „Im Journal speichern" / „Speichern & bearbeiten" | Status `done` |
| Bearbeiten → **„Fertig"** | Statements neu gebaut, Text/Titel/Summary, Aufgaben angelegt/gelöscht |
| Bearbeiten → **„Zurück"** | **nichts** (Draft verworfen, mit Rückfrage bei Änderungen) |
| Aufgaben-Tab: abhaken/bearbeiten/löschen | sofort |

**Merksatz:** Im Bearbeiten-Modus wird **erst bei „Fertig"** geschrieben — vorher
lebt alles nur im Draft (Speicher). App-Kill mittendrin = Notiz bleibt unverändert.

---

## 3. Bearbeiten-Modus

Vier Werkzeuge, alle im **Draft**, Commit erst mit „Fertig":

- **Titel** — antippen, tippen; oder „↻" neu generieren (LLM).
- **Kategorien (Pinsel)** — Tag antippen = Pinsel, über Wörter wischen markiert
  sie. **Eine Farbe pro Wort:** Übermalen **überschreibt** die alte Kategorie.
  Tag-`×` entfernt die Kategorie (+ ihre Markierungen) aus dem Draft.
- **Aufgaben** — „+ Aufgabe" → Kategorie wählen → **zusammenhängenden** Bereich
  über den Text ziehen → **✓** in der Sprechblase setzt die Aufgabe (Text =
  markierter Bereich). Eine Aufgabe erzeugt **zugleich** eine Kategorie-Stelle
  (dieselbe Überschreib-Regel wie der Pinsel). Bestehende Aufgaben sind
  unterstrichen; **langes Drücken** → System-Menü „Aufgabe entfernen" (kurz =
  Text bearbeiten).
- **Zusammenfassung** — „↻" verdichtet den aktuellen Draft neu.

Beim Commit werden **alle Statements aus den Markierungen neu gebaut** (alte weg,
neue rein) → nie überlappende/verwaiste Statements.

---

## 4. Aufgaben-Lebenszyklus

- **Herkunft:** automatisch (Pipeline erkennt To-dos) **oder** manuell (Bearbeiten-Modus).
- **Anker:** `sourceText` = die wörtliche Stelle in der Notiz (getrennt vom
  umbenennbaren Aufgaben-Text) → hält die **Unterstreichung** im Fließtext.
- **Erledigen** (Aufgaben-Tab): Unterstreichung **bleibt**.
- **Löschen** (Aufgaben-Tab **oder** Langdruck in der Notiz): Unterstreichung **weg**.
- **Notiz-Bezug:** „Zur Notiz" springt zum Eintrag. Wird die **Notiz gelöscht**,
  **bleibt die Aufgabe** — statt des Links steht dann „Notiz gelöscht".
- **Kategorie:** die Aufgabe liegt im Aufgaben-Tab unter ihrer Kategorie; wird
  die Kategorie gelöscht → „Ohne Kategorie" (kein Datenverlust).
- **Grenze:** Schreibst du im Bearbeiten-Modus *genau die Phrase* einer
  bestehenden Aufgabe weg, verschwindet ihre Unterstreichung (die Aufgabe selbst
  bleibt im Tab).

---

## 5. Löschen & Kaskaden

| Aktion | Effekt |
|---|---|
| **Notiz löschen** | Notiz + ihre Statements weg · **Aufgaben bleiben** (→ „Notiz gelöscht") |
| **Kategorie löschen** | Statements → Ersatz-Kategorie · Aufgaben → „Ohne Kategorie" (atomar) |
| **Aufgabe löschen** | nur die Aufgabe (Unterstreichung weg; Kategorie-Stelle bleibt) |
| **Alles löschen** (Werkzeug) | alle Aufnahmen + Statements + **alle Aufgaben** + aktive Job-Karten |

---

## 6. Absturz · App schließen · Hintergrund

- **Minimiert (App im Hintergrund, nicht weggewischt):** ein Foreground-Service
  hält den Prozess, die Verarbeitung läuft weiter. *(Geräte-Grenze: manche
  Samsung-OneUI beenden den Service beim Verlassen → dann läuft es gedrosselt;
  die Recovery ist das Netz.)*
- **App weggewischt / Absturz während der Verarbeitung:** beim nächsten Start
  nimmt die **Crash-Recovery** unfertige Notizen wieder auf — aus dem
  Rohtranskript (kein STT) bzw. neu transkribiert, wenn nur die WAV da ist.
  **Keine doppelten Aufgaben** (Auto-Aufgaben entstehen erst nach `ready`, die
  Recovery setzt nur davor an).
- **`ready` überlebt das Schließen:** kommt als „fertig zur Ansicht"-Karte
  zurück, nicht stillschweigend als angenommen in die Timeline.
- **Bearbeiten-Draft** wird **nicht** durabel gehalten: App-Kill im Bearbeiten =
  Notiz bleibt im letzten gespeicherten Stand.

---

## 7. Temporäre Aufnahmesprache

Eine Notiz trägt **eine** Sprache. Der Sprach-Chip im Aufnahme-/Tipp-Kopf stellt
die Erkennung **nur für diese eine** Notiz um (App-Sprache bleibt). Beim Wechsel
**während** einer laufenden Aufnahme kommt die Rückfrage „Sprache wechseln?" →
Verwerfen beginnt neu (die maßgebliche Transkription dekodiert die ganze WAV mit
einem Flag). Tippen: Sprachwechsel ändert nur das Verarbeitungs-Flag.

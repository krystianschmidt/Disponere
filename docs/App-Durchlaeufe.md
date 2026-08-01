# App-Durchläufe — Kurzüberblick

> Der schnelle Blick, **was in der App passiert und wann was gespeichert wird** —
> von der Aufnahme bis zum Bearbeiten, Löschen und Absturz. Bewusst knapp;
> Details stehen in [Pipeline-Kontrakt](konzept/Pipeline-Kontrakt.md) und den
> Phasen-Dokumenten. Stand: 2026-08-01 (Build `.93`).

---

## 1. Von der Aufnahme zur Notiz (die Kette)

Reden **oder** Tippen → dieselbe Pipeline (beim Tippen entfällt nur die
Transkription). Jede Stufe kann einzeln fehlschlagen, ohne die vorige zu verlieren.

| Stufe | Was passiert | Notiz-Status |
|---|---|---|
| Aufnahme | Mikro → WAV in `pending_audio` (überlebt Neustart; Recording-Screen besitzt sie) | *(noch keine Zeile)* |
| Einreihen | **Durabler Anker wird abgewartet**; erst nach `Ok` existiert/startet ein Job | `transcribing` (Audio) / `cleaning` (Text) |
| Transkribieren | Whisper → Rohtranskript | `transcribing` |
| Bereinigen | Qwen → Fließtext + Segmente | `cleaning` |
| Sortieren | e5 → Kategorie-Textstellen (Statements) | `classifying` |
| Zusammenfassen | Stichpunkte + Titel + Auto-Aufgaben | `summarizing` |
| Fertig verarbeitet | Recording + vollständige Statements **atomar** gespeichert, wartet auf Bestätigung | **`ready`** |
| Bestätigt | „Im Journal speichern" im Ergebnis-Screen | **`done`** → Timeline |

- Eine Aufnahme = **ein Eintrag-Paket** (nie pro Satz eine Notiz).
- Scheitert der Anker, bleibt die WAV beim Processing-Screen: Retry erzeugt genau
  einen neuen durablen Job; Zurück löscht die noch unübergebene WAV.
- Wird der Screen schon während des Anchor-Writes abgebaut, bleibt die WAV bis
  zu dessen Ergebnis erhalten: `Ok` übergibt sie an den Job, `Err` löscht sie.
- Scheitert erst die Transkription, bleiben der bestehende `transcribing`-Anker
  und dieselbe WAV retrybar. Ein erfolgreicher Retry oder Job-Abbruch löscht sie.
- Ein Job-Retry wird vor dem Lesen des Ankers einmalig reserviert; Doppeltaps
  starten deshalb nur einen Lauf. Ein bereits `ready` gespeichertes Ergebnis
  wird nach einem vorübergehenden Lesefehler nur erneut geöffnet — ohne Cleanup,
  Klassifikation, Zusammenfassung, Paket-Commit oder zusätzliche Auto-Aufgaben.
- War der ursprüngliche Job auf eine Kategorie oder Unterkategorie beschränkt,
  verwendet auch sein STT- oder Resume-Retry exakt dieselbe Beschränkung.
- Rohtranskript-Anker und finaler Abschluss sind zwei Haltbarkeitsgrenzen: Das
  Rohtranskript wird früh separat gespeichert; `ready` + Statements werden erst
  am Ende all-or-nothing ersetzt. Auto-Aufgaben folgen danach fail-soft.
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
| Pipeline-Stufen | Rohtranskript früh separat; Fließtext/Statements/Summary/Titel zunächst im Speicher |
| Pipeline-Ende | Recording `ready` + vollständige Statements in **einem atomaren Paket**; Aufgaben danach fail-soft |
| „Im Journal speichern" / „Speichern & bearbeiten" | Status `done` |
| Bearbeiten → **„Fertig"** | Statements neu gebaut, Text/Titel/Summary, Aufgaben angelegt/gelöscht |
| Bearbeiten → **„Zurück"** | **nichts** (Draft verworfen, mit Rückfrage bei Änderungen) |
| Aufgaben-Tab: abhaken/bearbeiten/löschen | sofort |

**Merksatz:** Im Bearbeiten-Modus wird **erst bei „Fertig"** geschrieben — vorher
lebt alles nur im Draft (Speicher). App-Kill mittendrin = Notiz bleibt unverändert.

Speichern/Verwerfen im Ergebnis-Screen und Löschen im Detail ändern Job oder
Navigation ebenfalls erst nach einem Repository-`Ok`. Bei `Err` bleiben Screen,
Job und persistierter Eintrag erhalten und die Aktion ist wiederholbar.

---

## 3. Bearbeiten-Modus

Vier Werkzeuge, alle im **Draft**, Commit erst mit „Fertig":

- **Titel** — antippen, tippen; oder „↻" neu generieren (LLM).
- **Kategorien (Pinsel)** — Tag antippen = Pinsel, über den Text ziehen markiert
  den **zusammenhängenden** Bereich Startwort…aktuelles Wort. **Eine Farbe pro
  Wort:** Übermalen **überschreibt** die alte Kategorie — nimmt man die
  Markierung wieder weg (zurückziehen oder Wort abwählen), **kommt die alte
  Kategorie zurück**. Eine Kategorie **ohne markierte
  Wörter verliert ihren Tag sofort** (nicht erst beim Speichern).
  Tag-`×` entfernt die Kategorie (+ ihre Markierungen) aus dem Draft.
- **Aufgaben** — der Aufgaben-Chip öffnet ein Sheet mit zwei Wegen:
  - **Kategorie wählen** → Hinzufügen-Modus (Chip **pulsiert** in ihrer Farbe) →
    **zusammenhängenden** Bereich über den Text ziehen → **✓** setzt die Aufgabe
    (Text = markierter Bereich). Das zuletzt gewählte Wort nochmal antippen hebt
    die Auswahl auf; Danebentippen verwirft nur die Auswahl, der Modus bleibt an.
    Eine bestehende Aufgabe antippen zeigt hier ebenfalls die ✕-Blase.
  - **„Aufgabe entfernen"** (rechts oben) → **Lösch-Modus** (Chip pulsiert
    warnfarben): alle bestehenden Aufgaben pulsieren, Antippen zeigt die
    ✕-Blase, nach dem Löschen **bleibt** man im Modus (mehrere hintereinander).
    Raus per Danebentippen oder erneutem Chip-Tap.
  - Die ✕-Blase schließt sich, wenn man dieselbe Aufgabe nochmal antippt. Eine Aufgabe erzeugt **zugleich** eine Kategorie-Stelle
  (dieselbe Überschreib-Regel wie der Pinsel). Bestehende Aufgaben sind
  unterstrichen; im Aufgaben-Modus **antippen** → **✕**-Sprechblase entfernt sie
  Im normalen Textfeld dient langes Drücken wieder nur der Textauswahl
  (Kopieren/Ausschneiden) — Aufgaben werden ausschließlich im Aufgaben-Modus
  entfernt.
- **Aufgabe und Kategorie hängen zusammen** (Regeln, die Widersprüche verhindern):
  - **Eine Aufgabe je Textstelle** — eine bestehende Aufgabe lässt sich **nicht
    überschreiben**: die neue Auswahl stoppt davor (bzw. startet nicht darauf)
    und erklärt sich. Wer die Stelle neu belegen will, entfernt erst die alte.
  - Wörter, die zu einer Aufgabe gehören, sind für den **Pinsel gesperrt** — eine
    Aufgabe behält die Kategorie ihres Textes (sonst stünde die Unterstreichung
    in der alten Farbe über Text in einer neuen Kategorie).
  - Das **Tag-`×` ist gesperrt**, solange **irgendeine** Aufgabe an der Kategorie
    hängt — gespeichert wie gerade gesetzt → erst die Aufgabe entfernen. Es
    kommt immer ein Hinweis; nichts wird still mit-gelöscht.
  - Verrutscht die Aufgaben-Markierung über eine kategorisierte Stelle, bekommt
    diese beim **Zurückziehen oder Abbrechen ihre Kategorie zurück**.
- **Rausklicken** — Tippen **neben** den Inhalt beendet Pinsel/Aufgaben-Auswahl und
  hebt Kategorie-Hervorhebung bzw. Text-/Tastatur-Auswahl auf. Ein Tipp **auf** den
  Text markiert weiterhin (bricht nichts ab).
- **Kein Springen** — Textfeld, Pinsel-Ansicht und Aufgaben-Auswahl haben dieselbe
  Schrift, Zeilenhöhe und denselben Rahmen; der Text bleibt beim Umschalten stehen.
- **Zusammenfassung** — „↻" verdichtet den aktuellen Draft neu.

Beim Commit werden **alle Statements aus den Markierungen neu gebaut** (alte weg,
neue rein) → nie überlappende/verwaiste Statements.

---

## 4. Aufgaben-Lebenszyklus

- **Herkunft:** automatisch (Pipeline erkennt To-dos) **oder** manuell (Bearbeiten-Modus).
- **Anker:** `sourceText` = die wörtliche Stelle in der Notiz (getrennt vom
  umbenennbaren Aufgaben-Text) → hält die **Unterstreichung** im Fließtext.
- **Erledigen** (Aufgaben-Tab): Unterstreichung **bleibt**.
- **Löschen** (Aufgaben-Tab **oder** in der Notiz: Aufgaben-Modus → antippen →
  ✕): Unterstreichung **weg**; die Kategorie-Stelle bleibt.
- **Kategorie ohne Aufgabe geht, Aufgabe ohne Kategorie-Tag nicht:** eine
  automatisch erkannte Aufgabe kann **ohne** Kategorie entstehen (Segment wurde
  nicht eingeordnet) — sie liegt dann unter „Ohne Kategorie" und ist grau
  unterstrichen. Manuell angelegte Aufgaben brauchen eine Kategorie.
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
| **Notiz löschen** | bei `Ok`: Notiz + ihre Statements weg · **Aufgaben bleiben** (→ „Notiz gelöscht"); bei `Err`: Detail bleibt offen |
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
- **STT-Fehler:** Anker und WAV bleiben erhalten; Retry und Recovery verwenden
  dieselbe Recording-ID, statt die Aufnahme zu verlieren oder zu duplizieren.
- Ein Resume löscht vorhandene Statements nicht vorab. Der alte konsistente
  Stand bleibt sichtbar, bis das neue Paket vollständig committen konnte.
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

---

## 8. Markdown teilen

Der Markdown-Inhalt wird nur für die Dauer des System-Share-Sheets als Datei
erzeugt: app-eigener Temp-Unterordner, zufälliger interner UUID-Name, gewünschter
Dateiname nur als Share-Metadatum. Nach Erfolg, Abbruch oder Fehler löscht ein
`finally` die Datei; Reste eines Prozessabbruchs entfernt der nächste Bootstrap
best-effort ausschließlich aus diesem Unterordner. Ein Share-Fehler bleibt im
aufrufenden Screen sichtbar.

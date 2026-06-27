# Pipeline-Kontrakt: Von der Aufnahme zur Zusammenfassung

> **Status-Anmerkung (2026-07-05, Umsetzung):** Dieser Kontrakt ist das Zielbild pro
> Stufe. Zwei Punkte weichen bewusst von früheren, gemessenen Entscheidungen ab und
> sind noch nicht entschieden (siehe CLAUDE.md):
> 1. *Embedding-Modell:* Kontrakt nennt EmbeddingGemma 300M — im Code ist **e5-base**
>    (EmbeddingGemma verlangte Android 12+ zum Spike-Zeitpunkt; e5 am Gold-Set gemessen).
> 2. *Datenmodell:* Kontrakt nennt `entry_categories`-Join — im Code sind es
>    `statements` (pro Segment eine Kategorie; Multi-Label entsteht über mehrere
>    Statements pro Eintrag; nötig für die Inline-Färbung des Mockups).
> 3. *Stufe 1 „wortgetreu" hat eine Modell-Grenze:* Whisper ist auf sauberen
>    Untertitel-Text trainiert und **lässt Füllwörter (ähm/äh), Stotterer und
>    Zögern von sich aus weg** — einen Verbatim-Modus gibt es nicht. Das
>    Roh-Transkript ist also „so wörtlich, wie das STT-Modell kann", nicht
>    Wort-für-Wort. Unser Code verändert danach nichts (einzige Ausnahme:
>    >3-fache Wort-Wiederholungen werden gekappt — Whisper-Halluzinations-Schutz).
>    Erkennungsfehler („Diese Send Test") sind STT-Genauigkeit, kein Cleanup.
> Alles Übrige (Rollentrennung, near-verbatim-Cleanup, Stufe-4-Entkopplung,
> Schwellenwert, Persistenz, „lieber leer als falsch") ist umgesetzt bzw. Prüfmaßstab.

**Zweck dieses Dokuments:** Definiert für jede Stufe der Verarbeitungspipeline
**exakt**, wie Eingabe und Ausgabe auszusehen haben, was erlaubt ist und was
verboten. Claude Code soll damit nicht mehr raten müssen, *wie ein gutes Ergebnis
aussieht* — der Kontrakt beschreibt das Zielbild pro Stufe, nicht nur den Datenfluss.

**Grundprinzip:** Jede Stufe hat einen definierten Input, einen definierten Output
und harte Regeln. Eine Stufe fasst niemals eine spätere Stufe mit an. Fehler werden
laut geworfen, nicht durch Fake-Daten kaschiert.

---

## Übersicht: Die fünf Stufen

```
[0] Aufnahme        Audio (PCM/WAV)              → Audiopuffer
[1] Transkription   Audiopuffer                  → Roh-Transkript (wortgetreu)
[2] Cleanup         Roh-Transkript               → Bereinigter Text (near-verbatim)
[3] Klassifizierung Bereinigter Text → Embedding → Kategorie-Zuordnungen (Multi-Label)
[4] Zusammenfassung Bereinigter Text (+ Kategorien) → Kurz-Zusammenfassung
                                                       → Encryption
```

**Reihenfolge ist bindend.** Klassifizierung läuft auf dem bereinigten Text und
**vor** der Verschlüsselung. Das Roh-Transkript wird immer erhalten.

---

## Stufe 0 — Aufnahme

**Input:** Mikrofon-Stream.
**Output:** Vollständiger Audiopuffer der abgeschlossenen Aufnahme (z. B. 16 kHz
mono PCM/WAV), plus optionale verworfene Chunk-Vorschau (Pseudo-Live).

**Regeln:**
- Audio-Capture und STT sind **entkoppelte Stufen** mit chunk-fähiger Schnittstelle.
  Nicht „Aufnahme fertig → eine Datei an Whisper", sondern ein Stream, der
  inkrementell verarbeitbar ist.
- Die Live-Vorschau (Pseudo-Live, Whisper auf 1–3-s-Chunks) ist **wegwerfbar** und
  wird **niemals persistiert**. Sie ist reines UX, keine Datenquelle.
- Maßgeblich ist allein der finale, vollständige Audiopuffer.

**Was ein gutes Ergebnis ausmacht:** Sauberer, vollständiger Puffer ohne
abgeschnittene Enden. Kein stiller Datenverlust bei App-Wechsel oder kurzem Pausieren.

---

## Stufe 1 — Transkription (Roh-Transkript)

**Input:** Vollständiger Audiopuffer aus Stufe 0.
**Output:** `raw_transcript` — der wortgetreue Text eines **einzigen vollständigen
Whisper-Laufs** über das Gesamt-Audio.

**Regeln:**
- Genau **ein** STT-Modell (Whisper) ist die Wahrheit. Kein separates Streaming-Modell.
- Das Roh-Transkript ist **wortgetreu**: Es enthält Füllwörter, Wiederholungen,
  Selbstkorrekturen, abgebrochene Sätze — so wie gesprochen. Hier wird **nichts**
  geglättet, gekürzt oder umformuliert.
- Das Roh-Transkript wird **immer** persistiert und **nie** überschrieben. Es ist die
  Transparenz-/Vertrauensbasis der App.

**Zielbild eines guten Outputs:**
> Ich äh wollte heute eigentlich früher los, aber der Termin beim Zahnarzt hat sich
> verschoben, also der war dann erst um drei, und danach hab ich noch mit Lisa
> telefoniert wegen dem Wochenende.

**Anti-Beispiel (falsch — das ist schon Cleanup):**
> Der Zahnarzttermin verschob sich auf 15 Uhr. Danach telefonierte ich mit Lisa
> wegen des Wochenendes.

Wenn Stufe 1 so etwas produziert, ist die Rollen­trennung verletzt: Glätten gehört
in Stufe 2, nicht hierher.

---

## Stufe 2 — Cleanup (Bereinigter Text, near-verbatim)

**Input:** `raw_transcript` aus Stufe 1.
**Output:** `cleaned_transcript` — lesbare, aber **near-verbatim** Fassung.

**Der Kern des Problems liegt meist hier.** „Cleanup" bedeutet **nicht**
Zusammenfassen, Umschreiben oder Interpretieren. Es bedeutet: minimale Eingriffe,
damit der Text lesbar wird, ohne die Aussage oder den Stil zu verändern.

**Erlaubt (und nur das):**
- Füllwörter entfernen (äh, ähm, halt, sozusagen).
- Offensichtliche Wortwiederholungen/Stotterer zusammenziehen
  („der der der Termin" → „der Termin").
- Selbstkorrekturen auflösen („um zwei, nee, um drei" → „um drei").
- Satzzeichen und Groß-/Kleinschreibung setzen.
- In Sinnabschnitte (Absätze) gliedern.

**Verboten:**
- Inhalt hinzufügen, der nicht gesagt wurde.
- Formulierungen „schöner" machen oder den Ton verändern.
- Kürzen/Zusammenfassen (das ist Stufe 4).
- Meinungen, Bewertungen, Coaching, Nachfragen. Die KI **sortiert, sie redet nicht mit.**
- Fakten interpretieren oder Schlüsse ziehen.

**Prompt-Prinzip (near-verbatim):** Der Cleanup-Prompt muss strikt konservativ und
über alle Plattformen **wortgleich** sein, um Cross-Model-Varianz zu minimieren (das
Cleanup-LLM darf je Plattform variieren, der Prompt nicht). Die Anweisung an das LLM
lautet sinngemäß: *„Gib den Text nahezu wortgetreu wieder. Entferne nur Füllwörter,
Stotterer und Selbstkorrekturen. Verändere keine Bedeutung, füge nichts hinzu, kürze
nicht. Antworte ausschließlich mit dem bereinigten Text, ohne Kommentar."*

**Zielbild eines guten Outputs** (aus dem Roh-Beispiel oben):
> Ich wollte heute eigentlich früher los, aber der Termin beim Zahnarzt hat sich
> verschoben — der war dann erst um drei. Danach hab ich noch mit Lisa telefoniert
> wegen dem Wochenende.

Beachte: Wortwahl, Umgangston („hab ich", „wegen dem") bleiben erhalten. Nur äh/also
raus, Interpunktion rein.

**Häufigste Fehlerquelle, die Claude Code beheben muss:** Das LLM „hilft" zu viel —
es fasst zusammen, formuliert um oder ergänzt Höflichkeitsfloskeln. Das ist die
Hauptursache für „die Ergebnisse sind nicht gut". Der Prompt muss das LLM aktiv
**bremsen**, nicht nur bitten.

---

## Stufe 3 — Klassifizierung (Multi-Label, Embedding-basiert)

**Input:** `cleaned_transcript` aus Stufe 2.
**Zwischenoutput:** Embedding-Vektor.
**Output:** Menge von Kategorie-Zuordnungen (0..n Lebensbereiche pro Eintrag),
geschrieben in die `entry_categories`-Join-Tabelle.

**Regeln:**
- **Multi-Label:** Ein Eintrag kann zu **mehreren** Lebensbereichen gehören.
  Datenmodell = `entries` + `categories` + `entry_categories` (Join), **kein** einzelnes
  `category_id`-Feld.
- **Embedding-Modell gepinnt** (EmbeddingGemma 300M) über alle Geräte hinweg —
  garantiert Sortier-Konsistenz. Wird als lokales App-Asset gebündelt.
- Klassifizierung läuft **vor** der Verschlüsselung, weil sie auf Klartext-Embeddings
  arbeitet.
- Zuordnung erfolgt über Ähnlichkeit zwischen Eintrags-Embedding und
  Kategorie-Referenz-Embeddings (Cosine-Similarity) mit einem **definierten
  Schwellenwert**. Der Schwellenwert ist ein bewusster Tuning-Parameter, kein
  Zufallswert — er muss dokumentiert und im Spike auf realer Hardware kalibriert werden.

**Was ein gutes Ergebnis ausmacht:**
- Jeder Eintrag bekommt die *inhaltlich passenden* Lebensbereiche — im Beispiel oben
  etwa „Gesundheit" (Zahnarzt) **und** „Soziales/Beziehungen" (Telefonat mit Lisa).
- Ein Eintrag ohne klaren Bezug bekommt eher **keine** erzwungene Kategorie als eine
  falsche. Lieber leer als falsch einsortiert.

**Anti-Muster:** Genau eine Kategorie pro Eintrag erzwingen (verletzt Multi-Label);
oder bei schwacher Ähnlichkeit trotzdem die „nächstbeste" Kategorie vergeben
(verwässert die Sortierqualität).

**Definition of Done für diese Stufe:** Der Schwellenwert ist explizit gesetzt und
kommentiert; die Zuordnung landet in `entry_categories`; ein Eintrag kann 0, 1 oder
mehrere Kategorien haben.

---

## Stufe 4 — Zusammenfassung

**Input:** `cleaned_transcript` (+ optional die zugeordneten Kategorien als Kontext).
**Output:** `summary` — eine **kurze**, sachliche Verdichtung des Eintrags.

**Erst hier** darf verdichtet werden. Das ist der einzige Ort in der Pipeline, an dem
Kürzen erlaubt und erwünscht ist.

**Regeln:**
- Die Zusammenfassung ist **kurz** (Zielrichtung: 1–2 Sätze oder wenige Stichpunkte,
  je nach Eintragslänge — konkrete Länge im Prompt festlegen).
- Sie bleibt **sachlich und sortierend**: fasst zusammen, was gesagt wurde. Keine
  Bewertung, kein Rat, kein Coaching, keine KI-Persona.
- Sie enthält **nur Inhalte aus dem Eintrag**. Nichts hinzudichten.
- Sie ersetzt weder `raw_transcript` noch `cleaned_transcript` — sie ergänzt sie.

**Zielbild eines guten Outputs** (aus dem Beispiel):
> Zahnarzttermin auf 15 Uhr verschoben; danach mit Lisa das Wochenende besprochen.

**Anti-Beispiele (falsch):**
- Zu lang / fast so lang wie der bereinigte Text (dann verdichtet sie nichts).
- Wertend: „Ein stressiger Tag — vergiss nicht, auf dich zu achten." (Coaching → verboten.)
- Erfindet Details, die nicht im Eintrag stehen.

**Nach Stufe 4:** Encryption. Ab hier arbeitet die Pipeline nur noch auf
verschlüsselten Feldern.

---

## Was persistiert wird (Datenmodell-Anker)

| Feld | Quelle | Regel |
|------|--------|-------|
| `raw_transcript` | Stufe 1 | Immer erhalten, nie überschrieben, wortgetreu |
| `cleaned_transcript` | Stufe 2 | near-verbatim, near-verbatim, near-verbatim |
| `entry_categories` (Join) | Stufe 3 | Multi-Label, 0..n, vor Encryption |
| `summary` | Stufe 4 | Kurz, sachlich, nur Eintragsinhalt |

UUIDs ab Tag 1, nullable `user_id` als Sync-Anker.

---

## Globale Regeln für alle Stufen

1. **Rollentrennung ist heilig.** Keine Stufe übernimmt die Aufgabe einer anderen.
   Wenn Cleanup zusammenfasst oder Transkription glättet, ist der Kontrakt gebrochen.
2. **Kein stiller Fake.** Stubs und Fehlerpfade werfen laut (Exception / klarer
   Fehlerzustand). Niemals stillschweigend Platzhalter- oder Fake-Daten zurückgeben,
   die wie ein echtes Ergebnis aussehen.
3. **Die KI sortiert, sie redet nicht mit.** Kein Coaching, keine Persona, keine
   Bewertung — in keiner Stufe.
4. **Reihenfolge bindend:** Roh → Cleanup → Klassifizierung → Zusammenfassung →
   Encryption. Klassifizierung immer vor Encryption.
5. **Prompts sind Vertrag, nicht Vorschlag.** Cleanup- und Summary-Prompt sind
   plattformübergreifend fixiert (Cross-Model-Varianz minimieren).

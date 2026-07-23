import 'package:powersync/powersync.dart';

const kSchema = Schema([
  Table('categories', [
    Column.text('user_id'),
    Column.text('name'),
    Column.integer('color_value'),
    Column.text('description'),
    Column.integer('sort_order'),
    // Unterkategorien als JSON-Array (z.B. `["Hauptjob","Nebenjob"]`). Neue Spalte
    // → Bestands-Zeilen liefern NULL, der Mapper behandelt das als leere Liste.
    Column.text('subcategories'),
    Column.text('updated_at'),
  ]),
  Table('recordings', [
    Column.text('user_id'),
    Column.text('created_at'),
    Column.text('updated_at'),
    Column.text('audio_path'),
    Column.text('raw_transcript'),
    // Bereinigter Fließtext (Füllwörter raus, zusammenhängend) — das Eintrags-Paket.
    Column.text('cleaned_text'),
    // Kurze Stichpunkte als JSON: [{"text":"…","categoryId":"…"}]
    Column.text('summary'),
    Column.text('status'),
    // Sprache der Aufnahme (ISO-639-1). Neue Spalte → Alt-Zeilen liefern NULL,
    // der Mapper behandelt das als 'de' (Altbestand ist deutsch).
    Column.text('language'),
    // Auto-generierter Kurz-Titel (LLM). Neue Spalte → Alt-Zeilen liefern NULL
    // = kein Titel (UI blendet die Zeile aus).
    Column.text('title'),
    // 0/1 — Titel vom Nutzer bestätigt/bearbeitet. NULL (Altbestand) = 0.
    Column.integer('title_confirmed'),
  ]),
  Table('statements', [
    Column.text('recording_id'),
    Column.text('user_id'),
    Column.text('text'),
    Column.text('category_id'),
    // Optionale Unterkategorie (Name). Neue Spalte → Alt-Zeilen liefern NULL.
    Column.text('subcategory'),
    Column.real('confidence'),
    Column.integer('user_confirmed'),
    Column.integer('order_index'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ]),
  // Aufgaben (Phase 2). done als 0/1. recording_id = Herkunft. Aufgaben gehören
  // zu einer Kategorie (category_id) + optionaler Unterkategorie — der Tab ist
  // danach gruppiert. Neue Spalten → Alt-Zeilen liefern NULL.
  Table('tasks', [
    Column.text('user_id'),
    Column.text('text'),
    Column.integer('done'),
    Column.text('recording_id'),
    Column.text('category_id'),
    Column.text('subcategory'),
    // Anker im bereinigten Text, den die Aufgabe unterstreicht — getrennt vom
    // (editierbaren) text. NULL bei Alt-/Auto-Aufgaben (Anzeige fällt auf text).
    Column.text('source_text'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ]),
]);

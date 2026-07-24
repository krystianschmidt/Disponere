-- Disponere — Schema (spiegelt lib/core/db/schema.dart 1:1).
-- Inhalt-Spalten tragen CHIFFRAT (Präfix enc:v1:, aus dem AP-2-Decorator);
-- Metadaten sind Klartext (Sync-Rules/RLS brauchen sie). Kategorien bleiben
-- Klartext (bewusste AP-2-Grenze).
--
-- WICHTIG (audio_path): Der PowerSync-Client führt audio_path in seinem Schema,
-- also erscheint die Spalte in den CRUD-Uploads → sie MUSS hier existieren, sonst
-- scheitert der PostgREST-Upsert an einer unbekannten Spalte. Die Audio-DATEI wird
-- NICHT gesynct; audio_path ist ein lokaler Pfad (nach der Transkription meist
-- NULL, weil die WAV gelöscht wird) und trägt nie Audio-Inhalt. TODO(ap4): alternativ
-- im Connector-uploadData strippen, falls der Pfad gar nicht am Server liegen soll.

create table if not exists categories (
  id            text primary key,
  user_id       text not null,
  name          text,            -- Klartext (Kategorie = strukturelle App-Config)
  color_value   bigint,
  description   text,            -- Klartext (Classifier-Prototyp)
  sort_order    integer,
  subcategories text,            -- JSON-Array (Klartext)
  updated_at    text
);

create table if not exists recordings (
  id             text primary key,
  user_id        text not null,
  created_at     text,
  updated_at     text,
  audio_path     text,           -- lokaler Pfad (meist NULL), s. Kopf-Kommentar
  raw_transcript text,           -- CHIFFRAT
  cleaned_text   text,           -- CHIFFRAT
  summary        text,           -- CHIFFRAT (JSON der Stichpunkte)
  status         text,
  language       text,
  title          text,            -- CHIFFRAT (Auto-Kurztitel, LLM)
  title_confirmed integer         -- Metadatum (0/1, Titel vom Nutzer bestätigt)
);

create table if not exists statements (
  id             text primary key,
  recording_id   text,
  user_id        text not null,
  text           text,           -- CHIFFRAT
  category_id    text,
  subcategory    text,
  confidence     double precision,
  user_confirmed integer,
  order_index    integer,
  created_at     text,
  updated_at     text
);

create table if not exists tasks (
  id           text primary key,
  user_id      text not null,
  text         text,             -- CHIFFRAT
  done         integer,
  recording_id text,
  category_id  text,
  subcategory  text,
  source_text  text,             -- CHIFFRAT (Anker im bereinigten Text)
  created_at   text,
  updated_at   text
);

-- Schlüssel-Tresor je Nutzer: nur Wrapper (ohne Passphrase/Recovery-Key
-- nutzlos). Ermöglicht Multi-Device-Unlock per Passphrase (AP-5).
create table if not exists user_keys (
  user_id                text primary key,
  argon2_salt            text,
  wrapped_dek_passphrase text,
  wrapped_dek_recovery   text,
  kdf_params             text,   -- JSON (opsLimit/memLimit)
  updated_at             text
);

create index if not exists idx_recordings_user on recordings (user_id);
create index if not exists idx_statements_user on statements (user_id);
create index if not exists idx_statements_rec  on statements (recording_id);
create index if not exists idx_tasks_user      on tasks (user_id);
create index if not exists idx_categories_user on categories (user_id);

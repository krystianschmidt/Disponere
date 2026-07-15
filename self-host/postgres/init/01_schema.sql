-- Disponere — Schema (spiegelt lib/core/db/schema.dart 1:1).
-- Inhalt-Spalten tragen CHIFFRAT (Präfix enc:v1:, aus dem AP-2-Decorator);
-- Metadaten sind Klartext (Sync-Rules/RLS brauchen sie). audio_path wird NICHT
-- gesynct (lokal). Kategorien bleiben Klartext (bewusste AP-2-Grenze).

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
  raw_transcript text,           -- CHIFFRAT
  cleaned_text   text,           -- CHIFFRAT
  summary        text,           -- CHIFFRAT (JSON der Stichpunkte)
  status         text,
  language       text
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

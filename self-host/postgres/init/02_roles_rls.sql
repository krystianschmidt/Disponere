-- Row Level Security: jeder authentifizierte Nutzer sieht/schreibt NUR eigene
-- Zeilen (user_id = auth.uid()). Ohne RLS könnte ein gültiges JWT fremde
-- (Chiffrat-)Zeilen überschreiben. anon (nicht eingeloggt) bekommt nichts.
--
-- auth.uid() defensiv definiert (supabase/postgres bringt es i.d.R. mit; hier
-- als Fallback, liest den JWT-Claim "sub", den PostgREST setzt). user_id ist
-- text (unsere UUIDs sind text) → Rückgabe text.

create schema if not exists auth;

create or replace function auth.uid() returns text
  language sql stable
as $$
  select nullif(current_setting('request.jwt.claims', true)::json ->> 'sub', '')::text
$$;

do $$
declare t text;
begin
  foreach t in array array['categories','recordings','statements','tasks','user_keys']
  loop
    execute format('grant select, insert, update, delete on %I to authenticated', t);
    execute format('alter table %I enable row level security', t);
    execute format('alter table %I force row level security', t);
    -- REPLICA IDENTITY FULL: PowerSync-Replikation trägt bei Update/Delete die
    -- vollständige alte Zeile (sonst nur der PK) → korrekte Downstream-Sync.
    execute format('alter table %I replica identity full', t);
    execute format(
      'create policy own_rows on %I using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
  end loop;
end $$;

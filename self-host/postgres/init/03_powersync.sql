-- Logical-Replication-Publication für PowerSync. PowerSync liest die Änderungen
-- dieser Tabellen aus dem WAL und streamt sie (nach Sync-Rules) an die Clients.
-- Der Publication-Name muss zur powersync/config.yaml passen ("powersync").

create publication powersync
  for table categories, recordings, statements, tasks, user_keys;

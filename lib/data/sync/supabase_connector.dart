import 'package:disponere/core/sync/sync_config.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// PowerSync ↔ self-hosted Backend (AP-3/AP-4).
///
/// - [fetchCredentials]: holt das GoTrue-JWT aus der Supabase-Session → PowerSync
///   validiert es und streamt die erlaubten (Chiffrat-)Zeilen (Sync-Rules über
///   `user_id`).
/// - [uploadData]: schreibt lokale Änderungen per PostgREST; die RLS-Policy
///   (`user_id = auth.uid()`) erzwingt „nur eigene Zeilen". Der Server sieht nur
///   Chiffrat (AP-2) + Metadaten.
///
/// **NOCH NICHT verdrahtet.** `db.connect(SupabaseConnector())` kommt erst beim
/// AP-4-Live-Schritt — und **erst wenn der E2EE-Decorator aktiv** ist, damit ab
/// der ersten Sekunde nur Chiffrat hochgeht (Implementierung §9). Voraussetzung:
/// [SyncConfig.isConfigured] und eine bestehende Supabase-Session (Magic-Link).
/// `TODO(ap4)`.
class SupabaseConnector extends PowerSyncBackendConnector {
  SupabaseConnector();

  SupabaseClient get _rest => Supabase.instance.client;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    final session = _rest.auth.currentSession;
    if (session == null) return null; // nicht eingeloggt → kein Sync
    return PowerSyncCredentials(
      endpoint: SyncConfig.powersyncUrl,
      token: session.accessToken,
      userId: session.user.id,
    );
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    try {
      for (final op in transaction.crud) {
        final table = _rest.from(op.table);
        switch (op.op) {
          case UpdateType.put:
            // Insert-or-replace; id gehört zu den Metadaten (Klartext).
            await table.upsert({...?op.opData, 'id': op.id});
          case UpdateType.patch:
            await table.update(op.opData!).eq('id', op.id);
          case UpdateType.delete:
            await table.delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } on PostgrestException catch (e) {
      // Datenfehler (Constraint/RLS/Typ) sind durch Retry NICHT behebbar → die
      // Transaktion bestätigen, damit die Upload-Queue nicht dauerhaft blockiert.
      // Transiente Fehler (Netz/5xx) weiterreichen → PowerSync versucht erneut.
      if (_isFatal(e)) {
        await transaction.complete();
      } else {
        rethrow;
      }
    }
  }

  /// Nicht-retrybare Postgres-Fehler: Datenexception (22xxx), Integritätsverletzung
  /// (23xxx), unzureichende Rechte (42501). Alles andere gilt als transient.
  bool _isFatal(PostgrestException e) {
    final code = e.code;
    if (code == null) return false;
    return code.startsWith('22') || code.startsWith('23') || code == '42501';
  }
}

import 'package:disponere/core/sync/sync_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Ohne --dart-define (Standard) muss Sync AUS sein — der Guard, der garantiert,
  // dass ein nicht provisioniertes Gerät nie versucht zu verbinden.
  test('SyncConfig: ohne dart-define ist Sync nicht konfiguriert (sicher aus)', () {
    expect(SyncConfig.supabaseUrl, isEmpty);
    expect(SyncConfig.supabaseAnonKey, isEmpty);
    expect(SyncConfig.powersyncUrl, isEmpty);
    expect(SyncConfig.isConfigured, isFalse);
  });
}

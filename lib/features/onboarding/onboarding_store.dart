import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Merkt sich, ob die Einführung schon gesehen wurde (Erststart-Erkennung).
/// Liegt im verschlüsselten Secure Storage — wie der DB-Schlüssel.
class OnboardingStore {
  static const _key = 'onboarding_seen_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> seen() async {
    try {
      return (await _storage.read(key: _key)) == '1';
    } catch (_) {
      return false; // im Zweifel Einführung zeigen
    }
  }

  Future<void> markSeen() async {
    try {
      await _storage.write(key: _key, value: '1');
    } catch (_) {/* best-effort */}
  }
}

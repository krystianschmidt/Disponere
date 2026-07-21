import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Verzeichnis für die (unverschlüsselte) WAV EINER noch nicht fertig
/// verarbeiteten Aufnahme.
///
/// Bewusst in `application-support` statt im temp-Verzeichnis: das temp-Verz.
/// kann das OS zwischen zwei App-Starts leeren — dann wäre die Crash-Recovery
/// (Transkription nach einem Absturz fortsetzen) unmöglich. Hier überlebt die
/// Datei einen Neustart. Sie wird gelöscht, sobald das Rohtranskript in der
/// VERSCHLÜSSELTEN DB steht (Pipeline) bzw. beim Abbrechen/Aufräumen — Klartext
/// liegt also nur so lange wie unvermeidbar auf der Platte.
Future<Directory> pendingAudioDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/pending_audio');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return dir;
}

import 'dart:io';

import 'package:disponere/core/diagnostics.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Einstiegspunkt des Task-Isolates des Foreground-Service.
///
/// **Pflicht** des Plugins: ohne `callback` (top-level, `@pragma('vm:entry-point')`,
/// der einen TaskHandler setzt) hält sich der Service NICHT — er startet, die
/// Benachrichtigung blitzt auf und er stoppt sofort wieder (genau der
/// Geräte-Befund). Siehe Plugin-Doku.
///
/// Der Handler tut bewusst NICHTS: unsere Pipeline läuft weiter im HAUPT-Isolate.
/// Dieses Isolate hat nur den Zweck, das Plugin zufriedenzustellen — es lädt
/// keine Modelle und macht keine Arbeit.
@pragma('vm:entry-point')
void processingTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_KeepAliveTaskHandler());
}

class _KeepAliveTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  // eventAction = nothing() → wird nie aufgerufen.
  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

/// Hält den App-Prozess bei Vordergrund-Priorität, solange Notizen verarbeitet
/// werden UND die App im Hintergrund ist.
///
/// **Warum:** Geht die App in den Hintergrund, friert/drosselt Android den
/// Prozess — die Verarbeitung (Whisper + Qwen) pausiert dann und liefe erst beim
/// Wieder-Öffnen weiter. Der einzige von Android vorgesehene Weg für laufende
/// Hintergrund-CPU-Arbeit ist ein Foreground-Service mit sichtbarer
/// Benachrichtigung (die Benachrichtigung ist Android-Vorgabe, keine
/// Design-Wahl). Wischt der Nutzer die App aus dem Verlauf (echtes Schließen),
/// endet der Service mit dem Prozess (`stopWithTask`) — dann läuft bewusst
/// nichts weiter; die Crash-Recovery fängt das beim nächsten Start auf.
///
/// Best-effort: schlägt Start/Stopp fehl (fehlende Erlaubnis, aggressive OEMs
/// wie Samsung, die den Service trotz allem beenden), wird das nur geloggt — die
/// App funktioniert weiter, die Verarbeitung läuft im Hintergrund dann eben
/// gedrosselt bzw. pausiert (Geräte-Befund Samsung: OneUI koppelt die
/// FGS-Sichtbarkeit an die Aktivität — nicht wegkonfigurierbar).
class ProcessingForegroundService {
  const ProcessingForegroundService();

  /// **In `main()` aufrufen** (Plugin-Vorgabe) — richtet den Kommunikations-Port
  /// zum Task-Isolate ein. Ohne das ist das Verhalten des Service undefiniert.
  static void initCommunicationPort() {
    if (!Platform.isAndroid) return;
    FlutterForegroundTask.initCommunicationPort();
  }

  static bool _initialized = false;

  /// Gewünschter Zustand (zuletzt angeforderter) + serialisierte Ausführung.
  ///
  /// WICHTIG: Anfragen dürfen NICHT verworfen werden, wenn gerade eine andere
  /// läuft. Ein früherer `_busy`-Riegel tat genau das — verließ der Nutzer die
  /// App, während noch ein Stopp lief, fiel der Start still weg und die
  /// Verarbeitung pausierte trotzdem. Stattdessen wird jede Anfrage an eine
  /// Kette gehängt und am Ende auf den ZULETZT gewünschten Zustand abgeglichen.
  static bool _desired = false;
  static Future<void> _chain = Future<void>.value();

  static void _init() {
    if (_initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'disponere_processing',
        channelName: 'Notiz-Verarbeitung',
        channelDescription: 'Aktiv, während eine Notiz verarbeitet wird.',
        // DEFAULT statt LOW: manche Samsung-Versionen behandeln LOW-Wichtigkeit
        // Foreground-Service-Benachrichtigungen als „wegwerfbar" und beenden den
        // Service. `onlyAlertOnce` + kein Ton/Vibration hält es trotzdem leise.
        channelImportance: NotificationChannelImportance.DEFAULT,
        priority: NotificationPriority.DEFAULT,
        enableVibration: false,
        playSound: false,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        // Kein wiederkehrendes Event — wir brauchen kein Task-Isolate, nur den
        // laufenden Prozess.
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowAutoRestart: false,
        // App aus dem Verlauf gewischt → Service endet mit. Genau gewünscht.
        stopWithTask: true,
      ),
    );
    _initialized = true;
  }

  /// Holt die Benachrichtigungs-Erlaubnis (Android 13+) — **nur im VORDERGRUND
  /// aufrufen**, z. B. wenn eine Aufnahme eingereiht wird.
  ///
  /// Warum getrennt: Der System-Dialog kann nur beantwortet werden, solange die
  /// App sichtbar ist. Fragten wir ihn erst beim Verlassen der App an (dort, wo
  /// wir den Service starten), erschiene er genau im Moment des Verschwindens,
  /// bliebe unbeantwortet — und ohne Erlaubnis beendet Android den
  /// Foreground-Service SOFORT wieder (Geräte-Log: `num : 1` → `num : 0` nach
  /// 400 ms, Verarbeitung danach gedrosselt). Android zeigt den Dialog ohnehin
  /// nur einmal; danach ist der Aufruf ein reiner Status-Abruf.
  Future<void> ensurePermission() async {
    if (!Platform.isAndroid) return;
    try {
      final status = await FlutterForegroundTask.checkNotificationPermission();
      if (status != NotificationPermission.granted) {
        final result =
            await FlutterForegroundTask.requestNotificationPermission();
        vlog('[Foreground] Benachrichtigungs-Erlaubnis: $result');
      }
      // Akku-Ausnahme: aggressive OEMs (Samsung) beenden den Foreground-Service
      // sonst nach Sekunden. Die per-App-Einstellung „Unbeschränkt" ist NICHT
      // dasselbe wie die ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS-Whitelist —
      // wir prüfen den echten Status und fragen ggf. den System-Dialog an
      // (nur im Vordergrund sinnvoll, daher hier beim Einreihen).
      final ignoring =
          await FlutterForegroundTask.isIgnoringBatteryOptimizations;
      vlog('[Foreground] isIgnoringBatteryOptimizations=$ignoring');
      if (!ignoring) {
        final ok = await FlutterForegroundTask.requestIgnoreBatteryOptimization();
        vlog('[Foreground] requestIgnoreBatteryOptimization -> $ok');
      }
    } catch (e) {
      vlog('[Foreground] Erlaubnis-Abfrage fehlgeschlagen: $e');
    }
  }

  /// Service soll laufen (idempotent). Die Anfrage geht nie verloren.
  Future<void> ensureRunning({
    required String title,
    required String text,
  }) {
    _desired = true;
    return _reconcile(title: title, text: text);
  }

  /// Service soll aus sein (idempotent) — App im Vordergrund oder Queue leer.
  Future<void> ensureStopped() {
    _desired = false;
    return _reconcile();
  }

  /// Gleicht den tatsächlichen Zustand auf [_desired] ab — streng nacheinander,
  /// damit sich schnelle Wechsel (App verlassen/zurückkommen) nicht überholen.
  Future<void> _reconcile({String? title, String? text}) {
    _chain = _chain.then((_) async {
      if (!Platform.isAndroid) return;
      try {
        final running = await FlutterForegroundTask.isRunningService;
        if (_desired && !running) {
          // NUR PRÜFEN, nicht anfragen: hier sind wir bereits im Begriff, in den
          // Hintergrund zu gehen — ein System-Dialog wäre nicht beantwortbar und
          // würde den Start vergiften (s. ensurePermission).
          final perm = await FlutterForegroundTask.checkNotificationPermission();
          if (perm != NotificationPermission.granted) {
            vlog('[Foreground] KEINE Benachrichtigungs-Erlaubnis ($perm) → kein '
                'Service; die Verarbeitung pausiert im Hintergrund wie bisher.');
            return;
          }
          _init();
          final result = await FlutterForegroundTask.startService(
            serviceTypes: const [ForegroundServiceTypes.dataSync],
            notificationTitle: title ?? 'Disponere',
            notificationText: text ?? '',
            // PFLICHT — ohne Callback stoppt der Service sofort wieder.
            callback: processingTaskCallback,
          );
          vlog('[Foreground] startService -> $result');
        } else if (!_desired && running) {
          await FlutterForegroundTask.stopService();
          vlog('[Foreground] Service gestoppt');
        } else {
          vlog('[Foreground] Zustand bereits korrekt (desired=$_desired, '
              'running=$running)');
        }
      } catch (e) {
        vlog('[Foreground] Abgleich fehlgeschlagen (desired=$_desired) — die '
            'Verarbeitung pausiert im Hintergrund wie bisher: $e');
      }
    });
    return _chain;
  }
}

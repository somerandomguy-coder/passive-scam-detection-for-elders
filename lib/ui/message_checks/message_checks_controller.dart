// Message checks proof of concept: the on / waiting / paused / off logic.
import 'package:flutter/foundation.dart';

import 'message_checks_api.dart';

class MessageChecksController extends ChangeNotifier {
  final MessageChecksApi api;
  MessageCheckStatus status = const MessageCheckStatus();
  bool busy = false;

  /// False when the Android side isn't there (desktop, web, tests).
  bool supported = true;

  /// Set by the app to open a verdict or the settings screen.
  void Function(OpenPayload payload)? onOpen;

  MessageChecksController(this.api) {
    api.setHandlers(onStateChanged: refresh, onOpen: (p) => onOpen?.call(p));
  }

  Future<void> refresh() async {
    try {
      status = await api.getStatus();
      notifyListeners();
    } catch (_) {
      // Not on Android (tests, desktop): stay off.
      supported = false;
      notifyListeners();
    }
  }

  /// "Turn on message checks", after the user read the explanation.
  /// 1. Ask to show notifications (warnings + the status notification).
  /// 2. Mark checks as on.
  /// 3. If Android access is missing, open its settings page. Checks start
  ///    by themselves once the user allows it and comes back.
  Future<void> turnOn() => _busy(() async {
    await api.requestPostNotifications();
    status = await api.setEnabled(true);
    if (!status.accessGranted) await api.openAccessSettings();
  });

  Future<void> pause() => _busy(() async => status = await api.setPaused(true));

  Future<void> resume() =>
      _busy(() async => status = await api.setPaused(false));

  /// Stops checking at once. Removing Android access is a separate,
  /// optional step the user does in Settings ([openAndroidSettings]).
  Future<void> turnOff() =>
      _busy(() async => status = await api.setEnabled(false));

  Future<void> openAndroidSettings() => api.openAccessSettings();

  /// One tap to Android's bubble setting. The status refreshes when the
  /// user comes back (MainActivity.onResume sends stateChanged).
  Future<void> openBubbleSettings() async {
    try {
      await api.openBubbleSettings();
    } catch (_) {}
  }

  /// "Show me": a practice bubble, so the user sees what a warning looks
  /// like before a real one arrives.
  Future<bool> showPracticeBubble() async {
    try {
      return await api.showPracticeBubble();
    } catch (_) {
      return false;
    }
  }

  Future<void> setAppChosen(String appId, bool chosen) => _busy(() async {
    final apps = {...status.apps};
    chosen ? apps.add(appId) : apps.remove(appId);
    status = await api.setApps(apps.toList());
  });

  Future<OpenPayload?> takeLaunchPayload() async {
    try {
      return await api.takeLaunchPayload();
    } catch (_) {
      return null;
    }
  }

  Future<void> _busy(Future<void> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      await f();
    } catch (_) {
      // Android side missing or failed: never crash, stay as we were.
      supported = false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

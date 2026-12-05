// Message checks proof of concept (Android). Talks to MainActivity.kt over a
// method channel. Carries settings and rule ids only, never message text.
import 'package:flutter/services.dart';

class KnownApp {
  final String id;
  final String label;
  const KnownApp(this.id, this.label);
}

class MessageCheckStatus {
  /// The user granted Android "Notification access" to Pausentry.
  final bool accessGranted;

  /// Pausentry may post notifications (needed for warnings and the status).
  final bool notificationsAllowed;

  /// Android lets STOP warnings open full screen (Android 14+ asks the user).
  final bool fullScreenAllowed;

  /// This Android has bubbles (Android 11+).
  final bool bubblesSupported;

  /// Android will show Pausentry's warnings as a bubble (the user allowed it).
  final bool bubblesAllowed;
  final bool enabled;
  final bool paused;
  final List<String> apps;
  final List<KnownApp> knownApps;

  const MessageCheckStatus({
    this.accessGranted = false,
    this.notificationsAllowed = false,
    this.fullScreenAllowed = false,
    this.bubblesSupported = false,
    this.bubblesAllowed = false,
    this.enabled = false,
    this.paused = false,
    this.apps = const [],
    this.knownApps = const [],
  });

  /// Checks are actually running.
  bool get active => enabled && accessGranted && !paused;

  /// Turned on in the app, but Android access is still missing.
  bool get waitingForAccess => enabled && !accessGranted;

  factory MessageCheckStatus.fromMap(Map<Object?, Object?> m) =>
      MessageCheckStatus(
        accessGranted: m['accessGranted'] == true,
        notificationsAllowed: m['notificationsAllowed'] == true,
        fullScreenAllowed: m['fullScreenAllowed'] == true,
        bubblesSupported: m['bubblesSupported'] == true,
        bubblesAllowed: m['bubblesAllowed'] == true,
        enabled: m['enabled'] == true,
        paused: m['paused'] == true,
        apps: [for (final a in (m['apps'] as List?) ?? const []) '$a'],
        knownApps: [
          for (final a in (m['knownApps'] as List?) ?? const [])
            KnownApp('${(a as Map)['id']}', '${a['label']}'),
        ],
      );
}

/// What a tapped Pausentry notification asks the app to open.
/// Only rule ids, band and the app's name: the message text is never sent.
class OpenPayload {
  final String open; // "alert", "paste", "shared" or "message_checks"
  final List<String> ruleIds;
  final String? band;
  final String? appLabel;

  /// The user tapped "I already replied or paid" on the warning.
  final bool acted;

  /// The real engine's sentences for this warning (Android only passes
  /// these from Pausentry's own notifications). Null for demo-rule alerts.
  final String? headline;
  final List<String> reasons;
  final String? action;
  final String? actedHeadline;
  final List<String> actedSteps;

  /// Text the user shared or selected in another app ("shared" only).
  final String? sharedText;

  const OpenPayload({
    required this.open,
    this.ruleIds = const [],
    this.band,
    this.appLabel,
    this.acted = false,
    this.headline,
    this.reasons = const [],
    this.action,
    this.actedHeadline,
    this.actedSteps = const [],
    this.sharedText,
  });

  /// Checked by the real engine in the background.
  bool get fromEngine => headline != null;

  bool get isAlert => open == 'alert' && (ruleIds.isNotEmpty || fromEngine);

  /// From a "couldn't read this message" reminder: open the paste check.
  bool get isPaste => open == 'paste';

  /// The user sent us text from another app: check it straight away.
  bool get isShared =>
      open == 'shared' && (sharedText?.trim().isNotEmpty ?? false);

  static const _maxSentence = 400;
  static const _maxShared = 5000;

  static String? _str(Object? v, int max) => v is String && v.trim().isNotEmpty
      ? (v.length > max ? v.substring(0, max) : v)
      : null;

  static List<String> _list(Object? v) => [
    if (v is List)
      for (final x in v.take(5))
        ?_str(x, _maxSentence),
  ];

  /// Reads only the known keys; anything else (e.g. a stray "text") is ignored.
  static OpenPayload? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final open = raw['open'];
    if (open is! String) return null;
    final ids = raw['ruleIds'];
    return OpenPayload(
      open: open,
      ruleIds: [
        if (ids is List)
          for (final id in ids)
            if (id is String && RegExp(r'^[A-Z0-9_]+$').hasMatch(id)) id,
      ],
      band: raw['band'] is String ? raw['band'] as String : null,
      appLabel: raw['appLabel'] is String ? raw['appLabel'] as String : null,
      acted: raw['acted'] == true,
      headline: open == 'alert' ? _str(raw['headline'], _maxSentence) : null,
      reasons: open == 'alert' ? _list(raw['reasons']) : const [],
      action: open == 'alert' ? _str(raw['action'], _maxSentence) : null,
      actedHeadline: open == 'alert'
          ? _str(raw['actedHeadline'], _maxSentence)
          : null,
      actedSteps: open == 'alert' ? _list(raw['actedSteps']) : const [],
      sharedText: open == 'shared' ? _str(raw['sharedText'], _maxShared) : null,
    );
  }
}

abstract class MessageChecksApi {
  Future<MessageCheckStatus> getStatus();
  Future<OpenPayload?> takeLaunchPayload();
  Future<void> openAccessSettings();
  Future<bool> requestPostNotifications();
  Future<MessageCheckStatus> setEnabled(bool on);
  Future<MessageCheckStatus> setPaused(bool paused);
  Future<MessageCheckStatus> setApps(List<String> apps);

  /// The warning screen closed: stop showing over the lock screen.
  Future<void> alertClosed();

  /// Opens Android's bubble setting for Pausentry (Samsung: "Floating
  /// notifications").
  Future<void> openBubbleSettings();

  /// Shows a practice bubble (no verdict). True if it was posted.
  Future<bool> showPracticeBubble();

  /// Android → app events.
  void setHandlers({
    required void Function() onStateChanged,
    required void Function(OpenPayload payload) onOpen,
  });
}

class MethodChannelMessageChecksApi implements MessageChecksApi {
  static const _ch = MethodChannel('au.pausentry/message_checks');

  Future<MessageCheckStatus> _status(String method, [Object? args]) async {
    final m = await _ch.invokeMapMethod<Object?, Object?>(method, args);
    return MessageCheckStatus.fromMap(m ?? const {});
  }

  @override
  Future<MessageCheckStatus> getStatus() => _status('getStatus');

  @override
  Future<OpenPayload?> takeLaunchPayload() async =>
      OpenPayload.fromMap(await _ch.invokeMethod<Object?>('takeLaunchPayload'));

  @override
  Future<void> openAccessSettings() => _ch.invokeMethod('openAccessSettings');

  @override
  Future<bool> requestPostNotifications() async =>
      await _ch.invokeMethod<bool>('requestPostNotifications') ?? false;

  @override
  Future<MessageCheckStatus> setEnabled(bool on) => _status('setEnabled', on);

  @override
  Future<MessageCheckStatus> setPaused(bool paused) =>
      _status('setPaused', paused);

  @override
  Future<MessageCheckStatus> setApps(List<String> apps) =>
      _status('setApps', apps);

  @override
  Future<void> openBubbleSettings() => _ch.invokeMethod('openBubbleSettings');

  @override
  Future<bool> showPracticeBubble() async =>
      await _ch.invokeMethod<bool>('showPracticeBubble') ?? false;

  @override
  Future<void> alertClosed() async {
    try {
      await _ch.invokeMethod('alertClosed');
    } catch (_) {}
  }

  @override
  void setHandlers({
    required void Function() onStateChanged,
    required void Function(OpenPayload payload) onOpen,
  }) {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'stateChanged':
          onStateChanged();
        case 'openPayload':
          final p = OpenPayload.fromMap(call.arguments);
          if (p != null) onOpen(p);
      }
    });
  }
}

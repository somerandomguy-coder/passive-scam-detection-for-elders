import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'background_check.dart';
import 'engine/engine.dart';
import 'ui/call_check_screen.dart';
import 'ui/demo_check_screen.dart';
import 'ui/inputs_api.dart';
import 'ui/message_checks/message_checks_api.dart';
import 'ui/message_checks/message_checks_controller.dart';
import 'ui/message_checks/message_checks_screen.dart';
import 'ui/message_checks/simulated_verdict_screen.dart';
import 'ui/paste_check_screen.dart';
import 'ui/screen_check/how_to_check_screen.dart';
import 'ui/screen_check/one_button_home.dart';
import 'ui/screen_check/screen_check_api.dart';
import 'ui/screen_check/screen_verdict_screen.dart';

// M0 skeleton. Builder C replaces this with lib/ui/* screens.
void main() => runApp(const PausentryApp());

/// Started by the Android notification listener in a headless engine.
@pragma('vm:entry-point')
void backgroundMain() => runBackgroundChecker();

final _navigator = GlobalKey<NavigatorState>();

class PausentryApp extends StatelessWidget {
  const PausentryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pausentry',
      navigatorKey: _navigator,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F4C5C),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        textTheme: const TextTheme(bodyLarge: TextStyle(fontSize: 20)),
      ),
      home: const _SkeletonHome(),
    );
  }
}

class _SkeletonHome extends StatefulWidget {
  const _SkeletonHome();

  @override
  State<_SkeletonHome> createState() => _SkeletonHomeState();
}

class _SkeletonHomeState extends State<_SkeletonHome> {
  /// The real deterministic engine for the demo screen (loads bundled data).
  late final Future<PausentryEngine> _demoEngine = PausentryEngine.load(
    rootBundle.loadString,
  );

  /// Message checks (trial, Android only).
  final _checks = MessageChecksController(MethodChannelMessageChecksApi());

  /// Screenshot OCR, on-device speech, full-screen warning access.
  final _inputs = MethodChannelInputsApi();

  /// "Check my screen": tile, helper notification, words read on the phone.
  final _screen = MethodChannelScreenCheckApi();

  @override
  void initState() {
    super.initState();
    _checks.onOpen = _open;
    _checks.refresh();
    _checks.takeLaunchPayload().then((p) {
      if (p != null) _open(p);
    });
  }

  Future<void> _open(OpenPayload p) async {
    final nav = _navigator.currentState;
    if (nav == null) return;
    if (p.isScreen) {
      // A fresh check from the tile or notification: start from Home.
      nav.popUntil((r) => r.isFirst);
      await nav.push(
        MaterialPageRoute(
          builder: (_) => ScreenVerdictScreen(
            engine: _demoEngine,
            api: _screen,
            onPaste: _openPaste,
          ),
        ),
      );
    } else if (p.isAlert) {
      final rules = DemoRuleBook.fromJson(
        await rootBundle.loadString(DemoRuleBook.asset),
      );
      await nav.push(
        MaterialPageRoute(
          builder: (_) => SimulatedVerdictScreen(
            payload: p,
            rules: rules,
            onCheckFully: () => _openPaste(p.appLabel),
          ),
        ),
      );
      // If the warning opened over the lock screen, leaving it returns to
      // the lock screen rather than the rest of the app.
      await _checks.api.alertClosed();
    } else if (p.isShared) {
      _openPaste(null, p.sharedText);
    } else if (p.isPaste) {
      _openPaste(p.appLabel);
    } else {
      _openChecks();
    }
  }

  void _openPaste([String? fromApp, String? text]) =>
      _navigator.currentState?.push(
        MaterialPageRoute(
          builder: (_) => PasteCheckScreen(
            engine: _demoEngine,
            fromApp: fromApp,
            inputs: _inputs,
            initialText: text,
          ),
        ),
      );

  void _openCall() => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => CallCheckScreen(engine: _demoEngine, inputs: _inputs),
    ),
  );

  void _openChecks() => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => MessageChecksScreen(
        controller: _checks,
        onAllowFullScreen: _inputs.openFullScreenSettings,
      ),
    ),
  );

  void _openHowTo() => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => HowToCheckScreen(api: _screen, onPaste: _openPaste),
    ),
  );

  void _openDemo() => _navigator.currentState?.push(
    MaterialPageRoute(builder: (_) => DemoCheckScreen(engine: _demoEngine)),
  );

  @override
  Widget build(BuildContext context) {
    // One-button experiment: one giant button, one small link, "More".
    return OneButtonHome(
      onBigButton: _openHowTo,
      onPaste: _openPaste,
      more: [
        MoreItem(Icons.image_search, 'Check a screenshot', _openPaste),
        MoreItem(Icons.phone_in_talk_outlined, 'Check a phone call', _openCall),
        MoreItem(
          Icons.notifications_active_outlined,
          'Alerts for new messages',
          _openChecks,
        ),
        MoreItem(Icons.play_circle_outline, 'Try an example', _openDemo),
      ],
      // Always visible while message checks are on or paused.
      footer: ListenableBuilder(
        listenable: _checks,
        builder: (_, _) => _checks.status.enabled
            ? MessageChecksStatusCard(
                controller: _checks,
                onOpenSettings: _openChecks,
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

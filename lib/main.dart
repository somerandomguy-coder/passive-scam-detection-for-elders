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
import 'ui/zero_ui/daily_summary.dart';
import 'ui/zero_ui/more_screen.dart';
import 'ui/zero_ui/status_home.dart';

// UX experiment "set and forget" (branch ux/zero-ui): the notification is
// the app. See docs/ux-experiments/zero-ui.md.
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

  /// Wording for the "Today: ..." line (shared with the evening summary).
  late final Future<DailySummaryCopy> _summaryCopy = rootBundle
      .loadString(DailySummaryCopy.asset)
      .then(DailySummaryCopy.fromJson);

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
    if (p.isAlert) {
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

  void _openMore() => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => MoreScreen(
        controller: _checks,
        onCheckMessage: _openPaste,
        onCheckCall: _openCall,
        onTryExample: () => _navigator.currentState?.push(
          MaterialPageRoute(
            builder: (_) => DemoCheckScreen(engine: _demoEngine),
          ),
        ),
        onAppsAndPrivacy: _openChecks,
        onAllowFullScreen: _inputs.openFullScreenSettings,
      ),
    ),
  );

  /// Set and forget: Home is welcome → setup steps → one calm status page.
  @override
  Widget build(BuildContext context) => ZeroUiHome(
    controller: _checks,
    copy: _summaryCopy,
    onMore: _openMore,
    onAllowFullScreen: _inputs.openFullScreenSettings,
  );
}

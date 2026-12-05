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
import 'ui/message_checks/simulated_verdict_screen.dart' show DemoRuleBook;
import 'ui/paste_check_screen.dart';
import 'ui/takeover/alert_content.dart';
import 'ui/takeover/pause_screens.dart';
import 'ui/takeover/takeover_api.dart';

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

  /// Read aloud and "Ask someone I trust" for the warning screens.
  final _takeover = MethodChannelTakeoverApi();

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
      final content = AlertContent.from(p, rules);
      void chose(PauseChoice _) => _checks.api.alertResolved();
      // UX experiment "The Pause": STOP takes over the whole screen,
      // "I already replied or paid" goes straight to PROTECT steps, CHECK
      // opens a calmer half-sheet.
      final Object? result;
      if (content.acted) {
        result = await nav.push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => ProtectTakeoverScreen(
              content: content,
              api: _takeover,
              onChoice: chose,
            ),
          ),
        );
      } else if (content.takesOver) {
        result = await nav.push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => PauseTakeoverScreen(
              content: content,
              api: _takeover,
              startAsking: p.ask,
              onChoice: chose,
            ),
          ),
        );
      } else {
        result = await nav.push(
          ModalBottomSheetRoute(
            isScrollControlled: true,
            builder: (_) =>
                CheckSheet(content: content, api: _takeover, onChoice: chose),
          ),
        );
      }
      await _takeover.stopSpeaking();
      // If the warning opened over the lock screen, leaving it returns to
      // the lock screen. "I won't reply" also goes back to the app the user
      // was in, if the warning interrupted them.
      await _checks.api.alertClosed(leaveApp: result == PauseChoice.wontReply);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pausentry')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          const Text(
            'A second opinion before you act.',
            style: TextStyle(
              fontSize: 28,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: Color(0xFF17313A),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Check a message on this phone and get one clear next step.',
            style: TextStyle(fontSize: 20, height: 1.4),
          ),
          const SizedBox(height: 20),
          // Always-visible state when message checks are on or paused.
          MessageChecksStatusCard(
            controller: _checks,
            onOpenSettings: _openChecks,
          ),
          ListenableBuilder(
            listenable: _checks,
            builder: (_, _) => _checks.status.enabled
                ? const SizedBox(height: 24)
                : const SizedBox.shrink(),
          ),
          _HomeAction(
            icon: Icons.content_paste_search,
            title: 'Check a message',
            detail: 'Paste a message or pick a screenshot of it.',
            onPressed: _openPaste,
          ),
          const SizedBox(height: 16),
          _HomeAction(
            icon: Icons.phone_in_talk_outlined,
            title: 'Check a phone call',
            detail: 'Tell us what the caller said. We never listen to calls.',
            onPressed: _openCall,
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: _checks,
            builder: (_, _) => _checks.status.enabled
                ? const SizedBox.shrink()
                : _HomeAction(
                    icon: Icons.notifications_active_outlined,
                    title: 'Check new message alerts',
                    detail: 'Opt in to checks for new notifications from apps you choose.',
                    outlined: true,
                    onPressed: _openChecks,
                  ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'See how it works',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Try a made-up example. It does not read your messages.',
                    style: TextStyle(fontSize: 18, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DemoCheckScreen(engine: _demoEngine),
                        ),
                      ),
                      icon: const Icon(Icons.play_circle_outline),
                      label: const Text(
                        'Try an example',
                        style: TextStyle(fontSize: 20),
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 56),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onPressed;
  final bool outlined;

  const _HomeAction({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onPressed,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(icon, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(detail, style: const TextStyle(fontSize: 18, height: 1.3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, size: 28),
        ],
      ),
    );
    final style = OutlinedButton.styleFrom(
      alignment: Alignment.centerLeft,
      foregroundColor: const Color(0xFF17313A),
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFF55717A), width: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      padding: EdgeInsets.zero,
      minimumSize: const Size.fromHeight(96),
    );
    if (outlined) {
      return OutlinedButton(onPressed: onPressed, style: style, child: content);
    }
    return FilledButton.tonal(
      onPressed: onPressed,
      style: style,
      child: content,
    );
  }
}

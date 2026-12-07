import 'package:flutter/foundation.dart' show kIsWeb;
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
import 'web_demo/web_demo.dart';
import 'web_demo/web_stubs.dart';

// Pausentry app entry point: the home screen and routing for alerts,
// shared text and the check screens.
void main() => runApp(const PausentryApp());

/// Started by the Android notification listener in a headless engine.
@pragma('vm:entry-point')
void backgroundMain() => runBackgroundChecker();

final _navigator = GlobalKey<NavigatorState>();

class PausentryApp extends StatefulWidget {
  /// Browser build: Android-only parts are stubbed and a demo panel pretends
  /// made-up messages arrive. Android builds are never in demo mode.
  final bool webDemo;
  const PausentryApp({super.key, this.webDemo = kIsWeb});

  @override
  State<PausentryApp> createState() => _PausentryAppState();
}

class _PausentryAppState extends State<PausentryApp> {
  /// The real deterministic engine for the check screens (bundled data).
  late final Future<PausentryEngine> _engine = PausentryEngine.load(
    rootBundle.loadString,
  );

  /// Web demo only: pretend made-up messages arrive. Lives here (above the
  /// navigator) so the demo panel can sit beside the phone on wide screens.
  late final WebDemoController? _demo = widget.webDemo
      ? (WebDemoController(
          engine: _engine,
          read: rootBundle.loadString,
          // A message "arrives" while another screen is open: go home,
          // where the pretend notification shows.
          beforeSend: () => _navigator.currentState?.popUntil((r) => r.isFirst),
        )..load())
      : null;

  @override
  Widget build(BuildContext context) {
    final demo = _demo;
    return MaterialApp(
      title: 'Pausentry',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F4C5C),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        textTheme: const TextTheme(bodyLarge: TextStyle(fontSize: 20)),
      ),
      home: _HomeScreen(webDemo: widget.webDemo, engine: _engine, demo: demo),
      // Web demo: on a wide screen the app sits in a phone frame with the
      // demo panel beside it; on a phone it fills the screen.
      builder: demo == null
          ? null
          : (context, child) => WebDemoShell(
              controller: demo,
              child: child ?? const SizedBox(),
            ),
    );
  }
}

class _HomeScreen extends StatefulWidget {
  final bool webDemo;
  final Future<PausentryEngine> engine;
  final WebDemoController? demo;
  const _HomeScreen({
    required this.webDemo,
    required this.engine,
    required this.demo,
  });

  @override
  State<_HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<_HomeScreen> {
  /// The real deterministic engine for the check screens.
  Future<PausentryEngine> get _demoEngine => widget.engine;

  /// Message checks (trial, Android only; a stub that stays off on web).
  late final _checks = MessageChecksController(
    widget.webDemo
        ? const WebMessageChecksApi()
        : MethodChannelMessageChecksApi(),
  );

  /// Screenshot OCR, on-device speech, full-screen warning access.
  late final InputsApi _inputs = widget.webDemo
      ? const WebInputsApi()
      : MethodChannelInputsApi();

  /// For "checked on …" / "stays on …" lines: the browser is no phone.
  String get _device => widget.webDemo ? 'this device' : 'this phone';

  /// Web demo only: pretend made-up messages arrive.
  WebDemoController? get _demo => widget.demo;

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
            device: _device,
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
            // No screenshot reading in a browser: hide the button.
            inputs: widget.webDemo ? null : _inputs,
            device: _device,
            initialText: text,
          ),
        ),
      );

  void _openCall() => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => CallCheckScreen(
        engine: _demoEngine,
        inputs: _inputs,
        device: _device,
      ),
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
  void dispose() {
    _demo?.dispose();
    super.dispose();
  }

  /// Web demo: the pretend notification floats over the top of the screen,
  /// like a heads-up notification on a phone.
  Widget _withDemoNotification(Widget body) {
    final demo = _demo;
    if (demo == null) return body;
    return Stack(
      children: [
        body,
        ListenableBuilder(
          listenable: demo,
          builder: (_, _) {
            final arrival = demo.current;
            if (arrival == null) return const SizedBox.shrink();
            void go(VoidCallback f) {
              demo.dismiss();
              f();
            }

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    child: DemoNotification(
                      arrival: arrival,
                      appLabel: demo.data?.app ?? 'Messages',
                      onOpenWarning: (p) => go(() => _open(p)),
                      onPaste: () => go(() => _openPaste(demo.data?.app)),
                      onDismiss: demo.dismiss,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final demo = _demo;
    // Wide screen: banner and demo panel sit beside the phone frame instead.
    final demoInline = demo != null && !WebDemoShell.besidePhone(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pausentry')),
      body: _withDemoNotification(
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            if (demoInline) ...[
              const WebDemoBanner(),
              const SizedBox(height: 20),
            ],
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
            Text(
              demo != null ? 'Check a message and get one clear next step.' : 'Check a message on this phone and get one clear next step.',
              style: const TextStyle(fontSize: 20, height: 1.4),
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
              detail: demo != null
                  ? 'Paste or type a message.'
                  : 'Paste a message or pick a screenshot of it.',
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
            // Web: no notification listener, so the demo panel pretends a
            // message arrived instead.
            if (demoInline)
              WebDemoPanel(controller: demo)
            else if (demo == null)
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
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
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
                            builder: (_) =>
                                DemoCheckScreen(engine: _demoEngine),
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

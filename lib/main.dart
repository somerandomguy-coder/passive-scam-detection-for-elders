import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'engine/engine.dart';
import 'ui/demo_check_screen.dart';
import 'ui/message_checks/message_checks_api.dart';
import 'ui/message_checks/message_checks_controller.dart';
import 'ui/message_checks/message_checks_screen.dart';
import 'ui/message_checks/simulated_verdict_screen.dart';
import 'ui/paste_check_screen.dart';

// M0 skeleton. Builder C replaces this with lib/ui/* screens.
void main() => runApp(const PausentryApp());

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
      nav.push(
        MaterialPageRoute(
          builder: (_) => SimulatedVerdictScreen(
            payload: p,
            rules: rules,
            onCheckFully: () => _openPaste(p.appLabel),
          ),
        ),
      );
    } else if (p.isPaste) {
      _openPaste(p.appLabel);
    } else {
      _openChecks();
    }
  }

  void _openPaste([String? fromApp]) => _navigator.currentState?.push(
    MaterialPageRoute(
      builder: (_) => PasteCheckScreen(engine: _demoEngine, fromApp: fromApp),
    ),
  );

  void _openChecks() => _navigator.currentState?.push(
    MaterialPageRoute(builder: (_) => MessageChecksScreen(controller: _checks)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pausentry')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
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
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DemoCheckScreen(engine: _demoEngine),
              ),
            ),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Try a demo message', style: TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _openPaste,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Check a message you got',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: _checks,
            builder: (_, _) => _checks.status.enabled
                ? const SizedBox.shrink()
                : OutlinedButton(
                    onPressed: _openChecks,
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Turn on message checks (trial)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          // Not built yet: shown disabled so the demo doesn't imply it works.
          const OutlinedButton(
            onPressed: null,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Check a phone call (coming soon)',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

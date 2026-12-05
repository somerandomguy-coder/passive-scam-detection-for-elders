import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'engine/engine.dart';
import 'ui/demo_check_screen.dart';

// M0 skeleton. Builder C replaces this with lib/ui/* screens.
void main() => runApp(const PausentryApp());

class PausentryApp extends StatelessWidget {
  const PausentryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pausentry',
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
  late final Future<PausentryEngine> _demoEngine =
      PausentryEngine.load(rootBundle.loadString);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pausentry')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => DemoCheckScreen(engine: _demoEngine))),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Try a demo message', style: TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(height: 24),
            // Not built yet: shown disabled so the demo doesn't imply they work.
            const OutlinedButton(
              onPressed: null,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Check your own message (coming soon)',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 20)),
              ),
            ),
            const SizedBox(height: 16),
            const OutlinedButton(
              onPressed: null,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Check a phone call (coming soon)',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 20)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

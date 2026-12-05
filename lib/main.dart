import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'engine/engine.dart';
import 'engine/models.dart';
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
  final _engine = PausentryEngine();

  /// The real deterministic engine for the demo screen (loads bundled data).
  late final Future<PausentryEngine> _demoEngine =
      PausentryEngine.load(rootBundle.loadString);
  Verdict? _verdict;

  Future<void> _run(Modality modality) async {
    final v = await _engine.check(CheckInput(modality: modality));
    setState(() => _verdict = v);
  }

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
              onPressed: () => _run(Modality.text),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Check a message', style: TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _run(Modality.call),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child:
                    Text('Check a phone call', style: TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => DemoCheckScreen(engine: _demoEngine))),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Try a demo message', style: TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(height: 32),
            if (_verdict != null) ...[
              Text(_verdict!.headline,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              for (final r in _verdict!.reasons) Text('• $r'),
            ],
          ],
        ),
      ),
    );
  }
}

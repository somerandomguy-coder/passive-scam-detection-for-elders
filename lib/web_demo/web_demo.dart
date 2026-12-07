// Web demo only: the demo banner, the demo panel and the pretend
// notification that stands in for Android's warning notification.
//
// The pretend notification says what MessageCheckNotifications.kt says on a
// phone (same titles, same buttons), and its sentences come only from the
// real engine via lib/background_check.dart. Nothing here decides a band.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../ui/band_style.dart';
import '../ui/message_checks/message_checks_api.dart';
import 'demo_messages.dart';

const _demoFill = Color(0xFFE3EEF9);
const _demoBorder = Color(0xFF1F4E79);

/// A made-up message that "arrived", and what Pausentry did about it.
class DemoArrival {
  final WebDemoMessage message;
  final DemoOutcome outcome;
  const DemoArrival(this.message, this.outcome);
}

class WebDemoController extends ChangeNotifier {
  final Future<PausentryEngine> engine;
  final Future<String> Function(String assetPath) read;

  /// Called before a message "arrives" (the app returns to its home screen,
  /// where the pretend notification shows).
  final VoidCallback? beforeSend;
  WebDemoController({
    required this.engine,
    required this.read,
    this.beforeSend,
  });

  WebDemoData? data;
  UnreadableCheck? _unreadable;
  DemoArrival? current;
  bool busy = false;
  bool failed = false;

  Future<void> load() async {
    try {
      data = WebDemoData.fromJson(await read(WebDemoData.asset));
      _unreadable = UnreadableCheck.fromJson(await read(UnreadableCheck.asset));
    } catch (_) {
      failed = true;
    }
    notifyListeners();
  }

  /// Pretend [m] just arrived in the messaging app.
  Future<void> send(WebDemoMessage m) async {
    final data = this.data, unreadable = _unreadable;
    if (data == null || unreadable == null || busy) return;
    beforeSend?.call();
    busy = true;
    current = null;
    notifyListeners();
    try {
      final outcome = await simulateArrival(
        await engine,
        unreadable,
        m,
        appLabel: data.app,
      );
      current = DemoArrival(m, outcome);
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void dismiss() {
    current = null;
    notifyListeners();
  }
}

/// The page around the app. Wide screen (a laptop): the app sits in a phone
/// frame with the banner and demo panel beside it. Narrow screen (a phone):
/// the app fills the screen and the home screen shows them inline.
class WebDemoShell extends StatelessWidget {
  final WebDemoController controller;
  final Widget child;
  const WebDemoShell({
    super.key,
    required this.controller,
    required this.child,
  });

  static const _background = Color(0xFFDCE3E6);
  static const _phoneWidth = 412.0;
  static const _sideWidth = 400.0;
  static const _gap = 48.0;

  /// True when the demo panel is beside the phone, not on the home screen.
  static bool besidePhone(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.beside ??
      false;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _background,
      child: LayoutBuilder(
        builder: (context, box) {
          final beside =
              box.maxWidth >= _phoneWidth + _gap + _sideWidth + 48 &&
              box.maxHeight >= 640;
          if (!beside) {
            return _ShellScope(
              beside: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: child,
                ),
              ),
            );
          }
          final height = math.min(box.maxHeight - 48, 880.0);
          return _ShellScope(
            beside: true,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: _sideWidth,
                    height: height,
                    child: Material(
                      type: MaterialType.transparency,
                      child: _SidePanel(controller: controller),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  _PhoneFrame(width: _phoneWidth, height: height, child: child),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ShellScope extends InheritedWidget {
  final bool beside;
  const _ShellScope({required this.beside, required super.child});

  @override
  bool updateShouldNotify(_ShellScope old) => old.beside != beside;
}

class _PhoneFrame extends StatelessWidget {
  final double width;
  final double height;
  final Widget child;
  const _PhoneFrame({
    required this.width,
    required this.height,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B2326),
        borderRadius: BorderRadius.circular(44),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(34), child: child),
    );
  }
}

class _SidePanel extends StatelessWidget {
  final WebDemoController controller;
  const _SidePanel({required this.controller});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pausentry',
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Color(0xFF17313A),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'A calm second opinion on suspicious texts and calls, for '
            'older Australians.',
            style: TextStyle(fontSize: 18, height: 1.4, color: kInk),
          ),
          const SizedBox(height: 16),
          const WebDemoBanner(),
          const SizedBox(height: 16),
          WebDemoPanel(controller: controller),
          const SizedBox(height: 12),
          const Text(
            'You can also use the phone: check a message, check a phone '
            'call, or try an example.',
            style: TextStyle(fontSize: 16, height: 1.4, color: kInk),
          ),
        ],
      ),
    );
  }
}

/// Always at the top of the web demo: what this is and isn't.
class WebDemoBanner extends StatelessWidget {
  const WebDemoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _demoFill,
          border: Border.all(color: _demoBorder, width: 2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.science_outlined, size: 28, color: _demoBorder),
            SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'This is a web demo. ',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(
                      text:
                          'It uses made-up messages only. The real Pausentry '
                          'is an Android app that checks messages on your '
                          'phone. Nothing you type here is saved or sent.',
                    ),
                  ],
                ),
                style: TextStyle(fontSize: 18, height: 1.4, color: kInk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Buttons that pretend a made-up message arrived, like
/// tool/send_test_message.sh does over USB on a debug build.
class WebDemoPanel extends StatelessWidget {
  final WebDemoController controller;
  const WebDemoPanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final data = controller.data;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: _demoBorder, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'DEMO · Pretend a message arrived',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _demoBorder,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'On an Android phone, Pausentry checks new messages for you. '
                'Tap a made-up message to see what would pop up.',
                style: TextStyle(fontSize: 18, height: 1.35, color: kInk),
              ),
              const SizedBox(height: 12),
              if (controller.failed)
                const Text(
                  "The demo couldn't load. Try reloading the page.",
                  style: TextStyle(fontSize: 18, color: kInk),
                )
              else if (data == null)
                const Center(child: CircularProgressIndicator())
              else
                for (final m in data.messages) ...[
                  _DemoButton(
                    message: m,
                    onPressed: controller.busy
                        ? null
                        : () => controller.send(m),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _DemoButton extends StatelessWidget {
  final WebDemoMessage message;
  final VoidCallback? onPressed;
  const _DemoButton({required this.message, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        foregroundColor: kInk,
        minimumSize: const Size.fromHeight(64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        side: const BorderSide(color: Color(0xFF55717A), width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(
        children: [
          const Icon(Icons.sms_outlined, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.label,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (message.expect.isNotEmpty)
                  Text(
                    'Shows: ${message.expect}',
                    style: const TextStyle(fontSize: 16),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The pretend notifications: the message as the messaging app shows it,
/// then what Pausentry posts about it (or that it stayed quiet).
class DemoNotification extends StatelessWidget {
  final DemoArrival arrival;
  final String appLabel;

  /// "See why" / tapping the warning: open the STOP or CHECK screen.
  final void Function(OpenPayload payload) onOpenWarning;

  /// "Paste for a full check" / "Check it".
  final VoidCallback onPaste;
  final VoidCallback onDismiss;

  const DemoNotification({
    super.key,
    required this.arrival,
    required this.appLabel,
    required this.onOpenWarning,
    required this.onPaste,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final m = arrival.message;
    return Material(
      elevation: 8,
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active_outlined, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Pretend notifications (demo)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  iconSize: 28,
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            _Bubble(
              header: '$appLabel · now',
              title: m.sender,
              body: m.displayText,
            ),
            const SizedBox(height: 10),
            _pausentryPart(),
          ],
        ),
      ),
    );
  }

  Widget _pausentryPart() {
    switch (arrival.outcome) {
      case NoWarning():
        return const _Bubble(
          header: 'Pausentry',
          title: 'No warning',
          body:
              'Pausentry stayed quiet. No strong scam signs, but still check '
              'before paying.',
          fill: Color(0xFFEDEDED),
          border: Color(0xFF555555),
        );
      case UnreadableReminder(:final appLabel):
        return _Bubble(
          header: 'Pausentry · trial check',
          title: 'New $appLabel message: check before you reply',
          body:
              "$appLabel didn't show the words, so Pausentry couldn't check "
              'it. If it asks for money, a code or your login, copy it into '
              'Pausentry first.',
          fill: const Color(0xFFEDEDED),
          border: const Color(0xFF555555),
          actions: [_Action('Check it', onPaste, primary: true)],
        );
      case Warning(:final payload, :final isStop):
        // Same wording as MessageCheckNotifications.postAlert.
        final title = isStop
            ? 'STOP. This $appLabel message looks like a scam'
            : 'CHECK this $appLabel message before you reply';
        final why = payload.reasons.isNotEmpty
            ? payload.reasons.first
            : 'It has signs that scammers use.';
        final todo =
            payload.action ??
            "Don't reply, tap links or pay yet. Check it yourself first.";
        final style = BandStyle.of(BandStyle.bandFromWire(payload.band));
        final acted = arrival.message.thenActed;
        return _Bubble(
          header: 'Pausentry · trial check',
          title: title,
          body: '$why\n\nWhat to do: $todo',
          fill: style.fill,
          border: style.border,
          onTap: () => onOpenWarning(payload),
          actions: [
            _Action('See why', () => onOpenWarning(payload), primary: !acted),
            _Action(
              'I already replied or paid',
              () => onOpenWarning(_acted(payload)),
              primary: acted,
            ),
            _Action('Paste for a full check', onPaste),
          ],
          hint: acted
              ? 'Demo: tap "I already replied or paid" to see the steps '
                    'Pausentry gives when someone has already acted.'
              : null,
        );
    }
  }

  static OpenPayload _acted(OpenPayload p) => OpenPayload(
    open: p.open,
    ruleIds: p.ruleIds,
    band: p.band,
    appLabel: p.appLabel,
    acted: true,
    headline: p.headline,
    reasons: p.reasons,
    action: p.action,
    actedHeadline: p.actedHeadline,
    actedSteps: p.actedSteps,
  );
}

class _Action {
  final String label;
  final VoidCallback onPressed;
  final bool primary;
  const _Action(this.label, this.onPressed, {this.primary = false});
}

class _Bubble extends StatelessWidget {
  final String header;
  final String title;
  final String body;
  final Color fill;
  final Color border;
  final List<_Action> actions;
  final VoidCallback? onTap;
  final String? hint;

  const _Bubble({
    required this.header,
    required this.title,
    required this.body,
    this.fill = const Color(0xFFF7F8FA),
    this.border = const Color(0xFFB8C4C8),
    this.actions = const [],
    this.onTap,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: border, width: 2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                header,
                style: const TextStyle(fontSize: 15, color: Color(0xFF3D4F55)),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: const TextStyle(fontSize: 18, height: 1.35, color: kInk),
              ),
              if (hint != null) ...[
                const SizedBox(height: 8),
                Text(
                  hint!,
                  style: const TextStyle(
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                    color: kInk,
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in actions)
                      a.primary
                          ? FilledButton(
                              onPressed: a.onPressed,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 56),
                                backgroundColor: border,
                              ),
                              child: Text(
                                a.label,
                                style: const TextStyle(fontSize: 18),
                              ),
                            )
                          : OutlinedButton(
                              onPressed: a.onPressed,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 56),
                                foregroundColor: kInk,
                                side: BorderSide(color: border, width: 1.5),
                              ),
                              child: Text(
                                a.label,
                                style: const TextStyle(fontSize: 18),
                              ),
                            ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

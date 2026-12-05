// Message checks proof of concept: explanation, turn on, status, pause, off.
import 'package:flutter/material.dart';

import 'message_checks_controller.dart';

const _ink = Color(0xFF1A1A1A);
const _body = TextStyle(fontSize: 20, height: 1.4, color: _ink);
const _h2 = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _ink);

class MessageChecksScreen extends StatelessWidget {
  final MessageChecksController controller;

  /// Opens Android's full-screen alert setting. Null hides that row.
  final VoidCallback? onAllowFullScreen;
  const MessageChecksScreen({
    super.key,
    required this.controller,
    this.onAllowFullScreen,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Message checks')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final s = controller.status;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const _PocBanner(),
                const SizedBox(height: 16),
                if (s.enabled) MessageChecksStatusCard(controller: controller),
                if (s.enabled) const SizedBox(height: 24),
                const Text('What this does', style: _h2),
                const SizedBox(height: 8),
                const Text(
                  'When a new message arrives in an app you choose below, '
                  'Pausentry reads the text that shows in the notification. '
                  'It checks it on this phone. If it looks like a scam, '
                  'Pausentry warns you straight away. If an app hides the '
                  'words, Pausentry reminds you to check it yourself.',
                  style: _body,
                ),
                const SizedBox(height: 16),
                if (s.enabled &&
                    !s.fullScreenAllowed &&
                    onAllowFullScreen != null) ...[
                  const Text('Make warnings hard to miss', style: _h2),
                  const SizedBox(height: 8),
                  const Text(
                    'Let Pausentry show a STOP warning on the whole screen, '
                    'like an alarm, even when the phone is locked. Turn on '
                    '"Full screen notifications" for Pausentry.',
                    style: _body,
                  ),
                  const SizedBox(height: 12),
                  _BigButton(
                    label: 'Allow full-screen warnings',
                    onPressed: onAllowFullScreen,
                  ),
                  const SizedBox(height: 24),
                ],
                if (s.enabled && s.bubblesSupported) ...[
                  _BubbleSection(controller: controller),
                  const SizedBox(height: 24),
                ],
                const Text('What it can see', style: _h2),
                const SizedBox(height: 8),
                const Text(
                  'Android calls this "Notification access". It lets Pausentry '
                  'see all your notifications. Pausentry ignores every app '
                  'you have not chosen. It never sees what you type, your '
                  'passwords or your PINs. It does not take pictures of your '
                  'screen.',
                  style: _body,
                ),
                const SizedBox(height: 16),
                const Text('What it keeps', style: _h2),
                const SizedBox(height: 8),
                const Text(
                  'Nothing. The message text is checked and then forgotten. '
                  'It is not saved and not sent anywhere.',
                  style: _body,
                ),
                const SizedBox(height: 16),
                const Text('How to stop it', style: _h2),
                const SizedBox(height: 8),
                const Text(
                  'Tap Pause or Turn off here, or on the "Message checks" '
                  'notification. To remove access fully, turn off '
                  'Pausentry in Android Settings, under Notification access.',
                  style: _body,
                ),
                const SizedBox(height: 24),
                const Text('Apps to check', style: _h2),
                for (final app in s.knownApps)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 56,
                    title: Text(app.label, style: _body),
                    value: s.apps.contains(app.id),
                    onChanged: controller.busy
                        ? null
                        : (v) => controller.setAppChosen(app.id, v),
                  ),
                if (s.knownApps.isEmpty)
                  const Text('Available on Android phones.', style: _body),
                const SizedBox(height: 24),
                if (!controller.supported)
                  const Text(
                    'Message checks work only on Android phones.',
                    style: _body,
                  )
                else if (!s.enabled)
                  _BigButton(
                    label: 'Turn on message checks',
                    onPressed: controller.busy ? null : controller.turnOn,
                  )
                else
                  _BigButton(
                    label: 'Remove access in Android Settings',
                    outlined: true,
                    onPressed: controller.openAndroidSettings,
                  ),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The always-visible state: on / waiting for access / paused, with
/// Pause (or Resume) and Turn off. Shown on Home and on this screen.
class MessageChecksStatusCard extends StatelessWidget {
  final MessageChecksController controller;
  final VoidCallback? onOpenSettings;
  const MessageChecksStatusCard({
    super.key,
    required this.controller,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.status;
        if (!s.enabled) return const SizedBox.shrink();
        final (title, detail, fill, border) = s.waitingForAccess
            ? (
                'Message checks: waiting',
                'Allow Pausentry in Android Settings, under Notification access, to start.',
                const Color(0xFFFFF4D6),
                const Color(0xFF8A6100),
              )
            : s.paused
            ? (
                'Message checks are paused',
                'Pausentry is not checking your messages.',
                const Color(0xFFEDEDED),
                const Color(0xFF555555),
              )
            : (
                'Message checks are ON',
                'New messages are checked on this phone. Nothing is saved.',
                const Color(0xFFE3EEF9),
                const Color(0xFF1F4E79),
              );
        return Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: border, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(detail, style: _body),
                if (!s.notificationsAllowed) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Notifications for Pausentry are off, so warnings '
                    'cannot be shown.',
                    style: _body,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: s.waitingForAccess
                          ? _SmallButton(
                              label: 'Open Settings',
                              onPressed: controller.openAndroidSettings,
                            )
                          : _SmallButton(
                              label: s.paused ? 'Resume' : 'Pause',
                              onPressed: controller.busy
                                  ? null
                                  : (s.paused
                                        ? controller.resume
                                        : controller.pause),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SmallButton(
                        label: 'Turn off',
                        outlined: true,
                        onPressed: controller.busy ? null : controller.turnOff,
                      ),
                    ),
                  ],
                ),
                if (onOpenSettings != null)
                  TextButton(
                    onPressed: onOpenSettings,
                    style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
                    child: const Text(
                      'More about message checks',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// UX experiment "A friend in a bubble": warnings arrive as a small round
/// Pausentry bubble (Android's own Bubbles feature, like Messenger chat
/// heads). One tap to allow it; one tap to see a practice bubble.
class _BubbleSection extends StatelessWidget {
  final MessageChecksController controller;
  const _BubbleSection({required this.controller});

  Future<void> _practice(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final shown = await controller.showPracticeBubble();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          shown
              ? 'Look for the round Pausentry bubble at the edge of your screen.'
              : 'Pausentry could not show a bubble on this phone.',
          style: const TextStyle(fontSize: 20),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowed = controller.status.bubblesAllowed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          allowed ? 'Warnings come in a bubble' : 'Get warnings in a bubble',
          style: _h2,
        ),
        const SizedBox(height: 8),
        Text(
          allowed
              ? 'When a message looks like a scam, a small round Pausentry '
                    'bubble appears. Tap it to see why and what to do.'
              : 'Pausentry can tap you on the shoulder with a small round '
                    'bubble, like a chat app does. To allow it, turn on '
                    '"Bubbles" for Pausentry and choose "All conversations". '
                    'On Samsung phones this is called "Floating notifications".',
          style: _body,
        ),
        const SizedBox(height: 12),
        if (!allowed) ...[
          _BigButton(
            label: 'Allow bubbles',
            onPressed: controller.openBubbleSettings,
          ),
          const SizedBox(height: 12),
        ],
        _BigButton(
          label: 'Show me a practice bubble',
          outlined: true,
          onPressed: () => _practice(context),
        ),
      ],
    );
  }
}

class _PocBanner extends StatelessWidget {
  const _PocBanner();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFE8EEF7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Text(
      'TRIAL FEATURE: uses simple demo rules. Results are simulated.',
      style: TextStyle(fontSize: 18, color: _ink),
    ),
  );
}

class _BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  const _BigButton({
    required this.label,
    this.onPressed,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22),
      ),
    );
    final style = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size.fromHeight(64)),
    );
    return outlined
        ? OutlinedButton(onPressed: onPressed, style: style, child: child)
        : FilledButton(onPressed: onPressed, style: style, child: child);
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  const _SmallButton({
    required this.label,
    this.onPressed,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size.fromHeight(56)),
    );
    final text = Text(label, style: const TextStyle(fontSize: 20));
    return outlined
        ? OutlinedButton(onPressed: onPressed, style: style, child: text)
        : FilledButton(onPressed: onPressed, style: style, child: text);
  }
}

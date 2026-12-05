// Small shared pieces for the set-and-forget screens. Big text (>= 20),
// big buttons (>= 56 dp), dark ink on light fills (WCAG AA). No green.
import 'package:flutter/material.dart';

const zInk = Color(0xFF1A1A1A);
const zBody = TextStyle(fontSize: 20, height: 1.4, color: zInk);
const zTitle = TextStyle(
  fontSize: 26,
  height: 1.2,
  fontWeight: FontWeight.w800,
  color: zInk,
);
const zH2 = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: zInk);

/// "On" blue and "paused" grey. Not band colours: this is the app's state,
/// not a verdict about any message.
const zOnFill = Color(0xFFE3EEF9);
const zOnBorder = Color(0xFF1F4E79);
const zOffFill = Color(0xFFEDEDED);
const zOffBorder = Color(0xFF555555);

class ZBigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  final IconData? icon;
  const ZBigButton({
    super.key,
    required this.label,
    this.onPressed,
    this.outlined = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final text = Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
    );
    final child = icon == null
        ? text
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28),
              const SizedBox(width: 10),
              Flexible(child: text),
            ],
          );
    final style = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size.fromHeight(64)),
      side: outlined
          ? WidgetStateProperty.all(
              const BorderSide(color: zOnBorder, width: 2),
            )
          : null,
    );
    return outlined
        ? OutlinedButton(onPressed: onPressed, style: style, child: child)
        : FilledButton(onPressed: onPressed, style: style, child: child);
  }
}

/// Small "trial" label, so nobody mistakes the prototype for a finished app.
class ZTrialNote extends StatelessWidget {
  final String text;
  const ZTrialNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF1F3F6),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: zBody),
  );
}

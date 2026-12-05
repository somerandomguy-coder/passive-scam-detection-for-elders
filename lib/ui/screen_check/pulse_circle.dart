// The big round "Is this a scam?" button, with a gentle pulse. The pulse
// stops when the phone asks for less motion (or [animate] is false).
import 'package:flutter/material.dart';

const kButtonTeal = Color(0xFF0F4C5C); // white text on this: 9.6:1 contrast

class PulseCircle extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;

  /// Gentle breathing ring. Off in tests and when the phone reduces motion.
  final bool animate;
  final double maxSize;

  const PulseCircle({
    super.key,
    required this.label,
    this.onPressed,
    this.animate = true,
    this.maxSize = 300,
  });

  @override
  State<PulseCircle> createState() => _PulseCircleState();
}

class _PulseCircleState extends State<PulseCircle>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !widget.animate || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final size = (width * 0.78).clamp(200.0, widget.maxSize);
    return SizedBox(
      width: size + 32,
      height: size + 32,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft halo that breathes in and out.
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, _) => Container(
              width: size + 8 + 24 * _pulse.value,
              height: size + 8 + 24 * _pulse.value,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x330F4C5C),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: widget.label,
            excludeSemantics: true,
            child: SizedBox(
              width: size,
              height: size,
              child: ElevatedButton(
                onPressed: widget.onPressed,
                style: ElevatedButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: kButtonTeal,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: kButtonTeal,
                  disabledForegroundColor: Colors.white,
                  elevation: 6,
                  padding: const EdgeInsets.all(28),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 34,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

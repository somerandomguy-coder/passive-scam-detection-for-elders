// One place for how each band looks. Grey / amber / orange / red; there is
// deliberately NO green and NO "safe" (AGENTS.md rule 1). Dark text on a
// light fill keeps WCAG AA contrast.
import 'package:flutter/material.dart';

import '../engine/models.dart';

const kInk = Color(0xFF1A1A1A);

class BandStyle {
  final Color fill;
  final Color border;
  const BandStyle(this.fill, this.border);

  static const _styles = {
    Band.noStrongSigns: BandStyle(Color(0xFFEDEDED), Color(0xFF555555)),
    Band.check: BandStyle(Color(0xFFFFF4D6), Color(0xFF8A6100)),
    Band.stop: BandStyle(Color(0xFFFFE8D6), Color(0xFFB34700)),
    Band.protect: BandStyle(Color(0xFFFDE2E2), Color(0xFFB00020)),
  };

  static BandStyle of(Band band) => _styles[band]!;

  /// For wire names from data files ("STOP", "CHECK", …). Unknown → CHECK,
  /// never lower.
  static Band bandFromWire(String? wire) => Band.values.firstWhere(
        (b) => b.wire == wire,
        orElse: () => Band.check,
      );
}

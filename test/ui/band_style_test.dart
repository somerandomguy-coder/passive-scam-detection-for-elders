import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/ui/band_style.dart';

void main() {
  test('no band is green (AGENTS.md rule 1)', () {
    for (final b in Band.values) {
      final s = BandStyle.of(b);
      for (final c in [s.fill, s.border]) {
        final g = c.g, r = c.r, bl = c.b;
        expect(g > r && g > bl, isFalse, reason: '$b uses a green colour');
      }
    }
  });

  test('unknown band names map to CHECK, never lower', () {
    expect(BandStyle.bandFromWire('STOP'), Band.stop);
    expect(BandStyle.bandFromWire('SAFE'), Band.check);
    expect(BandStyle.bandFromWire(null), Band.check);
  });
}

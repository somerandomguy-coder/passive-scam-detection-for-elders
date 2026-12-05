import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/engine/models.dart';

void main() {
  test('stub never returns noStrongSigns and serialises to schema shape',
      () async {
    final v = await PausentryEngine()
        .check(const CheckInput(modality: Modality.text, text: 'hello'));
    expect(v.band, isNot(Band.noStrongSigns));
    final json = v.toJson();
    expect(json['schema'], 'second-opinion-verdict/0.1');
    expect((json['risk'] as Map)['band'], 'CHECK');
    expect(json['recommended_actions'], isNotEmpty);
  });

  test('user who already acted gets PROTECT', () async {
    final v = await PausentryEngine().check(
        const CheckInput(modality: Modality.call, userAlreadyActed: true));
    expect(v.band, Band.protect);
  });

  test('maxBand never lowers', () {
    expect(maxBand(Band.stop, Band.check), Band.stop);
    expect(maxBand(Band.noStrongSigns, Band.check), Band.check);
  });
}

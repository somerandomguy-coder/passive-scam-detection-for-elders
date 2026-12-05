import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/chat/templates.dart';
import 'package:pausentry/engine/models.dart';

Verdict verdict(Band band,
        {List<String> reasons = const [], List<RecommendedAction>? actions}) =>
    Verdict(
      verdictId: 't',
      issuedAt: DateTime.utc(2026, 12, 5),
      modality: Modality.text,
      channel: Channel.sms,
      band: band,
      likelihood: 4,
      consequence: 4,
      actions: actions ??
          const [
            RecommendedAction(
                code: 'REPORT', priority: 3, plain: 'Report it to Scamwatch.'),
            RecommendedAction(
                code: 'DO_NOT_TAP',
                priority: 1,
                plain: "Don't tap the link and don't reply."),
          ],
      headline: '',
      reasons: reasons,
      provenance: const Provenance(engineVersion: 't', rulesVersion: 't'),
    );

void main() {
  late Templates t;

  setUpAll(() {
    t = Templates.fromYaml(
        File('assets/data/templates/en-AU.yaml').readAsStringSync());
  });

  group('wording rules', () {
    test('no template says "safe", "100%" or "guaranteed"', () {
      for (final s in t.allStrings()) {
        final l = s.toLowerCase();
        expect(l, isNot(contains('safe')), reason: s);
        expect(l, isNot(contains('100%')), reason: s);
        expect(l, isNot(contains('guarantee')), reason: s);
      }
    });

    test('no hard-coded phone numbers or web addresses (rule 3)', () {
      final phone = RegExp(r'\d[\d ]{4,}\d');
      final url = RegExp(r'https?://|www\.|\.com|\.gov|\.au\b|\.org');
      for (final s in t.allStrings()) {
        expect(phone.hasMatch(s), isFalse, reason: s);
        expect(url.hasMatch(s), isFalse, reason: s);
      }
    });

    test('sentences are short (≤ 25 words each)', () {
      for (final s in t.allStrings()) {
        for (final sentence in s.split(RegExp(r'(?<=[.!?])\s+'))) {
          final words = sentence.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
          expect(words.length, lessThanOrEqualTo(25), reason: sentence);
        }
      }
    });
  });

  group('headlines and intros', () {
    test('every band has a headline; the lowest never says safe', () {
      for (final b in Band.values) {
        expect(t.headline(b), isNotEmpty);
      }
      expect(t.headline(Band.noStrongSigns), contains('still check'));
      expect(t.headline(Band.stop), startsWith('STOP'));
    });

    test('PROTECT intro is reassuring and blame-free', () {
      expect(t.bandIntro(Band.protect), contains('many careful people'));
      expect(t.bandIntro(Band.protect), contains('not your fault'));
    });
  });

  group('actions', () {
    const codes = [
      'DO_NOT_TAP', 'HANG_UP_CALL_BACK', 'CONTACT_OFFICIAL', 'REPORT',
      'CALL_BANK_NOW', 'ASK_MY_PERSON', 'IDCARE', 'LIFELINE',
    ];

    test('every action code works with no channel at all', () {
      for (final c in codes) {
        final s = t.action(c);
        expect(s, isNotEmpty, reason: c);
        expect(s, isNot(contains('{')), reason: c);
      }
    });

    test('uses the verified directory phone when there is one', () {
      const ch = OfficialChannel(
          entityId: 'commbank', phone: '13 2221', verifiedAt: '2026-12-05');
      expect(t.action('HANG_UP_CALL_BACK', channel: ch, entityName: 'CommBank'),
          'Hang up. Then call CommBank yourself on 13 2221.');
    });

    test('prefers the app for CONTACT_OFFICIAL', () {
      const ch = OfficialChannel(
          entityId: 'commbank',
          phone: '13 2221',
          app: 'CommBank app',
          verifiedAt: '2026-12-05');
      expect(t.action('CONTACT_OFFICIAL', channel: ch, entityName: 'CommBank'),
          contains('Open the CommBank app yourself'));
    });

    test('unverified phone (null) falls back to generic wording', () {
      const ch = OfficialChannel(entityId: 'commbank', verifiedAt: 'unverified');
      final s = t.action('CALL_BANK_NOW', channel: ch, entityName: 'CommBank');
      expect(s, contains('back of your card'));
    });

    test('unknown code falls back to a careful generic action', () {
      expect(t.action('SOMETHING_NEW'), contains('yourself'));
    });
  });

  group('teach-back', () {
    test('per tactic, with a default', () {
      expect(t.teachBack(['urgency']), startsWith('Tip for next time'));
      expect(t.teachBack(['unknown_tactic']), startsWith('Tip for next time'));
      expect(t.teachBack(const []), isNotEmpty);
    });
  });

  group('chat chips', () {
    test('the five required chips exist', () {
      for (final id in [
        'why_scam', 'what_to_do', 'already_did_it', 'could_be_real', 'knew_my_name',
      ]) {
        expect(t.chipById(id), isNotNull, reason: id);
      }
    });

    test('matches typed questions to chips', () {
      expect(t.matchChip('Why is this a scam?')!.id, 'why_scam');
      expect(t.matchChip('but they knew my name and address')!.id, 'knew_my_name');
      expect(t.matchChip('oh no I already clicked it')!.id, 'already_did_it');
      expect(t.matchChip('what should I do now')!.id, 'what_to_do');
      expect(t.matchChip('is it really from the bank?')!.id, 'could_be_real');
      expect(t.matchChip('lovely weather today'), isNull);
    });

    test('answer fills reasons and the top-priority action', () {
      final v = verdict(Band.stop,
          reasons: ['The link is not CommBank\'s real website', 'It rushes you.']);
      final a = t.chipAnswer('why_scam', v);
      expect(a, contains("The link is not CommBank's real website."));
      expect(a, contains("Don't tap the link"));
      expect(a, isNot(contains('{')));
    });

    test('CHECK answer does not claim it is a scam', () {
      final a = t.chipAnswer('why_scam', verdict(Band.check, reasons: ['It asks for a code.']));
      expect(a, contains("can't be sure"));
    });

    test('free text with no match uses the fallback plus the action', () {
      final a = t.answer('lovely weather today', verdict(Band.stop));
      expect(a, contains("Don't tap the link"));
    });

    test('verdict with no actions still gets a careful action', () {
      final a = t.chipAnswer('what_to_do', verdict(Band.check, actions: const []));
      expect(a, contains('yourself'));
    });
  });

  test('fact sentences load and override the defaults', () {
    final copy = t.factCopy;
    expect(copy.get('F_NEW_DOMAIN', {'days': '3 days'}),
        'The website in the message was set up only 3 days ago.');
  });
}

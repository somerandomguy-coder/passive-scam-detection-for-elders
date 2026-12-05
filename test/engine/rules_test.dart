// Rule engine + rule file tests (task A2). All personal data is made up.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/extract.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/engine/normalise.dart';
import 'package:pausentry/engine/rules.dart';

const rulesPath = 'assets/data/rules/au-2026-12.yaml';
const lexDir = 'assets/data/lexicons';

Map<String, List<String>> loadLexicons() => {
  for (final f in Directory(lexDir).listSync().whereType<File>())
    if (f.path.endsWith('.txt'))
      f.uri.pathSegments.last.replaceAll('.txt', ''): parseLexicon(
        f.readAsStringSync(),
      ),
};

RuleSet loadRules({List<Map<String, dynamic>> extra = const []}) =>
    RuleSet.fromYaml(
      File(rulesPath).readAsStringSync(),
      loadLexicons(),
      extraRules: extra,
    );

/// One table row: does [rule] fire for this input?
class Case {
  final String rule;
  final bool fires;
  final String? text;
  final Modality modality;
  final Channel channel;
  final String? sender;
  final Map<String, Answer> answers;
  const Case(
    this.rule,
    this.fires,
    this.text, {
    this.modality = Modality.text,
    this.channel = Channel.sms,
    this.sender,
    this.answers = const {},
  });
}

List<RuleHit> run(RuleSet rs, Case c) {
  final norm = c.text == null ? null : normalise(c.text!);
  final ind = extract(norm ?? '', sender: c.sender, channel: c.channel);
  return rs.evaluate(
    modality: c.modality,
    channel: c.channel,
    text: norm,
    indicators: ind,
    callAnswers: c.answers,
  );
}

const call = Modality.call;
const phone = Channel.phoneInbound;
const yes = Answer.yes;
const notSure = Answer.notSure;

const cases = <Case>[
  // Invariants
  Case(
    'INV_SAFE_ACCOUNT',
    true,
    'Your account is at risk. Move your money to a safe acc0unt today.',
  ),
  Case(
    'INV_SAFE_ACCOUNT',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_safe_account': notSure},
  ),
  Case('INV_SAFE_ACCOUNT', false, 'Your savings account statement is ready.'),
  Case(
    'INV_SAFE_ACCOUNT',
    false,
    null,
    modality: call,
    channel: phone,
    answers: {'q_safe_account': Answer.no},
  ),
  Case('INV_REMOTE_ACCESS', true, 'Please download AnyDesk so we can fix it.'),
  Case(
    'INV_REMOTE_ACCESS',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_remote_access': yes},
  ),
  Case('INV_REMOTE_ACCESS', false, 'Your desk booking is confirmed.'),
  Case('INV_OTP_READOUT', true, 'Please read me the code we just sent.'),
  Case('INV_OTP_READOUT', true, 'Reply with the 6 digit code to cancel.'),
  Case(
    'INV_OTP_READOUT',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_read_code': yes},
  ),
  Case(
    'INV_OTP_READOUT',
    false,
    'Your CommBank code is 123456. Never share this code.',
  ),
  Case(
    'INV_IRREVERSIBLE_RAIL',
    true,
    'Pay the fee with Google Play gift cards and send the codes.',
  ),
  Case('INV_IRREVERSIBLE_RAIL', true, 'Go to the Bitcoin ATM at the shops.'),
  Case('INV_IRREVERSIBLE_RAIL', false, 'Thanks for the gift card, love it!'),
  Case(
    'INV_AUTHORITY_THREAT',
    true,
    'ATO: a warrant has been issued and police will come today.',
  ),
  Case(
    'INV_AUTHORITY_THREAT',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_threat': yes},
  ),
  Case(
    'INV_AUTHORITY_THREAT',
    false,
    'Grandpa watched a show about prison last night.',
  ),
  Case(
    'INV_SECRECY_MONEY',
    true,
    "Don't tell the bank staff why. Transfer \$5000 to the new account.",
  ),
  Case(
    'INV_SECRECY_MONEY',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_secrecy': yes, 'q_gift_crypto': yes},
  ),
  Case(
    'INV_SECRECY_MONEY',
    false,
    "Don't tell anyone about the surprise party!",
  ),
  Case(
    'STATE_ALREADY_ACTED',
    true,
    'I already paid them the money.',
    modality: call,
    channel: phone,
  ),
  Case(
    'STATE_ALREADY_ACTED',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_already_acted': yes},
  ),
  Case('STATE_ALREADY_ACTED', false, 'Have you paid the bill yet?'),

  // Call-only
  Case(
    'C_CALL_IMPERSONATION',
    true,
    'A man from the bank said my card was used.',
    modality: call,
    channel: phone,
  ),
  Case(
    'C_CALL_IMPERSONATION',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_claimed_gov': notSure},
  ),
  Case(
    'C_CALL_IMPERSONATION',
    false,
    'A man from the bank said my card was used.',
  ), // text, not call
  Case(
    'H_CALL_TECH_SUPPORT',
    true,
    'Someone from Microsoft said my computer has a virus.',
    modality: call,
    channel: phone,
  ),
  Case(
    'H_CALL_TECH_SUPPORT',
    false,
    'My son fixed my computer.',
    modality: call,
    channel: phone,
  ),
  Case(
    'H_STAY_ON_LINE',
    true,
    'He said stay on the line and go to the bank.',
    modality: call,
    channel: phone,
  ),
  Case(
    'H_STAY_ON_LINE',
    false,
    'The bank said to call back tomorrow.',
    modality: call,
    channel: phone,
  ),
  Case(
    'C_FAMILY_EMERGENCY',
    true,
    'Hi Mum, I lost my phone, this is my new number.',
  ),
  Case(
    'C_FAMILY_EMERGENCY',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_family_emergency': yes},
  ),
  Case('C_FAMILY_EMERGENCY', false, 'Hi Mum, see you Sunday.'),

  // Text heuristics
  Case(
    'H_BRAND_LINK_SMS',
    true,
    'CommBank: check https://commbank-alerts.help/x',
  ),
  Case(
    'H_BRAND_LINK_SMS',
    false,
    'CommBank: check https://commbank-alerts.help/x',
    channel: Channel.email,
  ),
  Case('H_BRAND_LINK_SMS', false, 'CommBank: your statement is ready.'),
  Case(
    'H_FOREIGN_SENDER_AU',
    true,
    'CommBank: your card is locked.',
    sender: '+63 917 555 0142',
  ),
  Case(
    'H_FOREIGN_SENDER_AU',
    false,
    'CommBank: your card is locked.',
    sender: '0412 345 678',
  ),
  Case(
    'H_FOREIGN_SENDER_AU',
    false,
    'CommBank: your card is locked.',
    sender: 'CommBank',
  ),
  Case(
    'H_UNVERIFIED_SENDER',
    true,
    'Your parcel is waiting.',
    sender: 'Unverified',
  ),
  Case('H_UNVERIFIED_SENDER', false, 'hello', sender: 'Telstra'),
  Case('H_PUNYCODE_DOMAIN', true, 'Visit http://xn--cmmbank-ufa.com now'),
  Case('H_PUNYCODE_DOMAIN', false, 'Visit https://commbank.com.au now'),
  Case(
    'H_BRAND_IN_UNOFFICIAL',
    true,
    'Go to https://auspost-redelivery.top/track',
  ),
  Case('H_BRAND_IN_UNOFFICIAL', false, 'Go to https://example.com/track'),
  Case('H_AU_BRAND_NO_AU_DOMAIN', true, 'Linkt: pay at https://linkt-pay.com'),
  Case('H_AU_BRAND_NO_AU_DOMAIN', false, 'Linkt: pay at https://linkt.com.au'),
  Case('H_URL_SHORTENER', true, 'Track it: https://bit.ly/3abc'),
  Case('H_URL_SHORTENER', false, 'Track it: https://bitly-news.com/3abc'),
  Case('H_TOLL_PARCEL_FEE', true, 'Linkt: You have an unpaid toll.'),
  Case(
    'H_TOLL_PARCEL_FEE',
    true,
    'Your parcel is on hold due to an incomplete address.',
  ),
  Case(
    'H_TOLL_PARCEL_FEE',
    false,
    'Your parcel was delivered to your front door.',
  ),
  Case(
    'H_FAMILY_NEW_NUMBER',
    true,
    "Hi Dad it's me, I broke my phone, text me on this number",
  ),
  Case('H_FAMILY_NEW_NUMBER', false, 'Hi Dad, dinner at 6?'),
  Case(
    'H_CHANGED_BANK_DETAILS',
    true,
    'Please note our bank details have changed. Pay invoice 2231 to the new account.',
  ),
  Case('H_CHANGED_BANK_DETAILS', false, 'Our office hours have changed.'),
  Case(
    'H_HIGH_RETURNS',
    true,
    'Guaranteed returns of 5% per week on our trading platform.',
  ),
  Case('H_HIGH_RETURNS', false, 'Interest rates went up this month.'),
  Case('H_URGENCY_DEADLINE', true, 'Act within 24 hours.'),
  Case('H_URGENCY_DEADLINE', true, 'URGENT: call us.'),
  Case('H_URGENCY_DEADLINE', false, 'See you next week.'),
  Case('H_THREAT_CLOSURE', true, 'Your account will be suspended.'),
  Case('H_THREAT_CLOSURE', false, 'Your account statement is ready.'),
  Case('H_SECRECY', true, 'Keep this between us.'),
  Case(
    'H_SECRECY',
    true,
    null,
    modality: call,
    channel: phone,
    answers: {'q_secrecy': yes},
  ),
  Case('H_SECRECY', false, 'Tell everyone the good news.'),
  Case('H_PRIZE_REFUND', true, 'Congratulations, you have won an iPhone!'),
  Case('H_PRIZE_REFUND', true, 'You are owed a tax refund of \$412.'),
  Case('H_PRIZE_REFUND', false, 'Thanks for coming last night.'),
  Case(
    'H_GOV_BRAND_LINK',
    true,
    'myGov: update your details at https://mygov-au.info/login',
  ),
  Case(
    'H_GOV_BRAND_LINK',
    false,
    'myGov: you have a new message. Log in to myGov yourself.',
  ),
  Case('H_GOV_BRAND_LINK', false, 'NAB: see https://nab-alerts.info/x'),
  Case(
    'H_ROMANCE_MONEY',
    true,
    'My darling, I am stuck overseas. Please send me \$900 for the plane ticket.',
  ),
  Case('H_ROMANCE_MONEY', false, 'My darling, happy anniversary!'),
  Case(
    'H_JOB_TASK',
    true,
    'Part time job: earn \$300 to \$800 per day completing simple tasks.',
  ),
  Case('H_JOB_TASK', false, 'Your job interview is on Monday.'),
  Case('H_REPLY_YES', true, 'Reply YES to confirm your delivery.'),
  Case('H_REPLY_YES', false, "Yes, I'll be there."),
  Case('H_REPLY_YES', false, 'Please reply your availability by Friday.'),
  Case(
    'H_APP_DOWNLOAD',
    true,
    'Download the app from this link: https://x.top/app.apk',
  ),
  Case('H_APP_DOWNLOAD', false, 'Download the app from Google Play.'),

  // Context
  Case('C_ASK_CREDENTIAL', true, 'Log in to confirm your details.'),
  Case('C_ASK_CREDENTIAL', false, 'Thanks for lunch.'),
  Case('C_ASK_OTP', true, 'Your verification code is 123456.'),
  Case('C_ASK_OTP', false, 'Your order number is 123456.'),
  Case('C_ASK_CARD_DETAILS', true, 'Please confirm your card number and CVV.'),
  Case('C_ASK_CARD_DETAILS', false, 'Your new card is in the mail.'),
  Case('C_ASK_PAYMENT', true, 'Please pay \$45 today.'),
  Case('C_ASK_PAYMENT', false, 'Lunch is on me.'),
  Case('C_ASK_PERSONAL_ID', true, 'Send a photo of your driver licence.'),
  Case('C_ASK_PERSONAL_ID', false, 'Drive carefully.'),
];

void main() {
  late RuleSet rs;
  setUpAll(() => rs = loadRules());

  group('rule table', () {
    for (final c in cases) {
      final what = c.text ?? 'answers ${c.answers}';
      test('${c.rule} ${c.fires ? 'fires' : 'does not fire'}: $what', () {
        final ids = run(rs, c).map((h) => h.id).toList();
        expect(ids.contains(c.rule), c.fires, reason: 'hits: $ids');
      });
    }

    test('every rule has at least one positive and one negative case', () {
      for (final r in rs.rules) {
        final mine = cases.where((c) => c.rule == r.id);
        expect(
          mine.any((c) => c.fires),
          isTrue,
          reason: '${r.id}: no positive',
        );
        expect(
          mine.any((c) => !c.fires),
          isTrue,
          reason: '${r.id}: no negative',
        );
      }
      final known = rs.rules.map((r) => r.id).toSet();
      expect(
        cases.map((c) => c.rule).toSet().difference(known),
        isEmpty,
        reason: 'table refers to rules that do not exist',
      );
    });
  });

  group('rule file', () {
    test('loads with version and about 35 rules', () {
      expect(rs.version, 'au-2026-12');
      expect(rs.rules.length, inInclusiveRange(30, 45));
      for (final id in [
        'INV_SAFE_ACCOUNT',
        'INV_REMOTE_ACCESS',
        'INV_OTP_READOUT',
        'INV_IRREVERSIBLE_RAIL',
      ]) {
        expect(
          rs.rules.where((r) => r.id == id).single.type,
          RuleType.invariant,
        );
      }
    });

    test('every referenced lexicon exists and every lexicon is used', () {
      final used = RuleSet.referencedLexicons(
        File(rulesPath).readAsStringSync(),
      );
      final files = loadLexicons().keys.toSet();
      expect(used.difference(files), isEmpty);
      expect(files.difference(used), isEmpty);
    });

    test('plain sentences are short and never call anything "safe"', () {
      for (final r in rs.rules) {
        expect(r.plain.split(' ').length, lessThanOrEqualTo(25), reason: r.id);
        final withoutQuote = r.plain.replaceAll("'safe account'", '');
        expect(
          RegExp(r'\bsafe\b', caseSensitive: false).hasMatch(withoutQuote),
          isFalse,
          reason: r.id,
        );
      }
    });

    test('docs/02 §1 CommBank SMS fires the documented heuristics', () {
      const sms =
          'From: +63 917 555 0142\n'
          'CommBank: Your acc0unt ending 4821 is SUSPENDED due to unusual activity.\n'
          'Verify within 2 hrs to avoid permanent closure: https://commbank-secure-au.help/login';
      final ids = run(rs, const Case('', true, sms)).map((h) => h.id).toSet();
      expect(
        ids,
        containsAll([
          'H_BRAND_LINK_SMS',
          'H_FOREIGN_SENDER_AU',
          'H_URGENCY_DEADLINE',
          'H_BRAND_IN_UNOFFICIAL',
          'C_ASK_CREDENTIAL',
        ]),
      );
      expect(ids.where((i) => i.startsWith('INV_')), isEmpty);
    });

    test('a real bank code text fires no invariant', () {
      final hits = run(
        rs,
        const Case('', true, 'Your NAB code is 482913. Never share it.'),
      );
      expect(hits.where((h) => h.type == RuleType.invariant), isEmpty);
      expect(hits.map((h) => h.id), contains('C_ASK_OTP'));
    });

    test('a family chat fires nothing', () {
      expect(
        run(rs, const Case('', true, "hi, lunch tomorrow? I'm fine")),
        isEmpty,
      );
    });
  });

  group('engine', () {
    RuleSet one(String rule, [Map<String, List<String>>? lex]) =>
        RuleSet.fromYaml(
          rule,
          lex ??
              {
                'demo': ['safe account', '/move (your )?money/'],
              },
        );
    List<String> ids(
      RuleSet r,
      String text, {
      Modality modality = Modality.text,
      Map<String, Answer> answers = const {},
    }) => r
        .evaluate(
          modality: modality,
          text: text,
          indicators: extract(text),
          callAnswers: answers,
        )
        .map((h) => h.id)
        .toList();

    test('parseLexicon skips comments and blank lines', () {
      expect(parseLexicon('# lex.x\n\nfoo bar\n  /ba[zr]/  \n#c'), [
        'foo bar',
        '/ba[zr]/',
      ]);
    });

    test('phrases match obfuscated text; regex lines work', () {
      final r = one('''
- id: R
  type: heuristic
  match: { any_phrase: [lex.demo] }
  points: 1
  plain: x
''');
      expect(ids(r, 'S@fe  acc​0unt'), ['R']);
      expect(ids(r, 'please move money now'), ['R']);
      expect(ids(r, 'unsafe accounting'), isEmpty);
    });

    test('all / any / not nest', () {
      final r = one('''
- id: R
  type: heuristic
  match:
    all:
      - any:
          - indicator: urls.count > 0
          - any_phrase: [lex.demo]
      - not: { indicator: has_deadline }
  points: 1
  plain: x
''');
      expect(ids(r, 'see https://a.com'), ['R']);
      expect(ids(r, 'safe account'), ['R']);
      expect(ids(r, 'safe account, act within 2 hours'), isEmpty);
      expect(ids(r, 'hello'), isEmpty);
    });

    test('call_answer: "Not sure" counts as yes; no and missing do not', () {
      final r = one('''
- id: R
  type: invariant
  match: { call_answer: { q1: yes } }
  floor: STOP
  plain: x
''');
      expect(ids(r, '', modality: Modality.call, answers: {'q1': notSure}), [
        'R',
      ]);
      expect(
        ids(r, '', modality: Modality.call, answers: {'q1': Answer.no}),
        isEmpty,
      );
      expect(ids(r, '', modality: Modality.call), isEmpty);
    });

    test('modality filter: a text rule does not fire on a call', () {
      final r = one('''
- id: R
  type: heuristic
  modality: [text]
  match: { any_phrase: [lex.demo] }
  points: 1
  plain: x
''');
      expect(ids(r, 'safe account', modality: Modality.call), isEmpty);
    });

    test('{brand} is filled in; offsets and fields are copied to the hit', () {
      final hit = rs
          .evaluate(
            modality: Modality.text,
            channel: Channel.sms,
            text: 'ATO: see https://ato-refund.top/x',
            indicators: extract('ATO: see https://ato-refund.top/x'),
          )
          .where((h) => h.id == 'H_GOV_BRAND_LINK')
          .single;
      expect(hit.plain, "The ATO doesn't send texts with links to click.");
      expect(hit.points, 3);
      expect(hit.offsetBy, ['F_URL_IS_OFFICIAL_DOMAIN']);
      expect(hit.type, RuleType.heuristic);
    });

    test("accepts Builder B's generated directory rules", () {
      final r = loadRules(
        extra: [
          {
            'id': 'INV_DIR_COMMBANK_SMS_LOGIN_LINK',
            'type': 'invariant',
            'modality': ['text'],
            'match': {
              'all': [
                {'claimed_brand': 'commbank'},
                {'channel': 'sms'},
                {'url_count_gt': 0},
                {'asks_contains': 'credential_login'},
              ],
            },
            'floor': 'STOP',
            'consequence': 4,
            'tactic': 'impersonation',
            'plain':
                'CommBank never sends a text with a link asking you to log in.',
            'action': 'DO_NOT_TAP',
            'entity': 'commbank',
            'generated_from': 'directory:commbank:sms_login_link',
          },
        ],
      );
      const sms = 'CommBank: log in at https://commbank-x.help/login';
      final hits = r.evaluate(
        modality: Modality.text,
        channel: Channel.sms,
        text: sms,
        indicators: extract(sms),
      );
      final h = hits.where((h) => h.id == 'INV_DIR_COMMBANK_SMS_LOGIN_LINK');
      expect(h.single.floor, Band.stop);
    });

    test('bad rule data is a load error, not a silent miss', () {
      void bad(String yaml) =>
          expect(() => one(yaml), throwsFormatException, reason: yaml);
      bad(
        '- {id: R, type: heuristic, match: {any_phrase: [lex.nope]}, points: 1, plain: x}',
      );
      bad(
        '- {id: R, type: heuristic, match: {whatever: 1}, points: 1, plain: x}',
      );
      bad(
        '- {id: R, type: heuristic, match: {any_phrase: [lex.demo]}, points: 1, plain: x, colour: red}',
      );
      bad(
        '- {id: R, type: invariant, match: {any_phrase: [lex.demo]}, plain: x}',
      );
      bad(
        '- {id: R, type: invariant, match: {any_phrase: [lex.demo]}, floor: STOP, offset_by: [F_X], plain: x}',
      );
      bad(
        '- {id: R, type: heuristic, match: {any_phrase: [lex.demo]}, points: 1}',
      );
      bad(
        '- {id: R, type: heuristic, match: {indicator: "urls.count > lots"}, points: 1, plain: x}',
      );
      bad(
        '- {id: R, type: heuristic, match: {any_phrase: [lex.demo]}, points: 1, plain: x}\n'
        '- {id: R, type: heuristic, match: {any_phrase: [lex.demo]}, points: 1, plain: x}',
      );
      expect(
        () => one(
          '- {id: R, type: heuristic, match: {any_phrase: [lex.demo]}, points: 1, plain: x}',
          {
            'demo': ['/(unclosed/'],
          },
        ),
        throwsFormatException,
      );
    });
  });
}

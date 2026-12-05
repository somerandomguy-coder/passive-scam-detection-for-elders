// Tier-1 preprocessing tests (task A1): normalise, redact, extract.
// All personal data below is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/extract.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/engine/normalise.dart';
import 'package:pausentry/engine/redact.dart';

const commbankSms = '''
From: +63 917 555 0142
CommBank: Your acc0unt ending 4821 is SUSPENDED due to unusual activity.
Verify within 2 hrs to avoid permanent closure: https://commbank-secure-au.help/login
Margaret Smith, 12 Rose St''';

void main() {
  group('normalise', () {
    test('strips zero-width characters', () {
      expect(normalise('ac​co‌u‍n﻿t⁠'), 'account');
    });

    test('maps fullwidth and maths-bold letters to ASCII', () {
      expect(normalise('ＣｏｍｍＢａｎｋ'), 'CommBank');
      expect(normalise('\u{1D402}\u{1D428}\u{1D426}\u{1D426}'), 'Comm');
    });

    test('collapses spaces, keeps single line breaks and original case', () {
      expect(
        normalise('  Hello \t  World \r\n\r\n\nNext  '),
        'Hello World\nNext',
      );
    });

    test('maps curly quotes to straight ones', () {
      expect(normalise('Don\u2019t say \u201Chi\u201D'), 'Don\'t say "hi"');
    });
  });

  group('matchForm', () {
    test('de-leets obfuscated words', () {
      expect(matchForm('Your acc0unt'), 'your account');
      expect(matchForm('P@yID'), 'payid');
      expect(matchForm('B1tc01n'), 'bitcoin');
      expect(matchForm(r'pa$$word'), 'password');
    });

    test('collapses dotted single letters', () {
      expect(matchForm('The A.T.O says'), 'the ato says');
    });

    test('zero-width split words still match', () {
      expect(matchForm('Saf​e acc​0unt'), 'safe account');
    });

    test('leaves plain numbers alone (negative)', () {
      expect(matchForm('within 24 hours'), 'within 24 hours');
      expect(matchForm(r'pay $500'), r'pay $500');
      expect(matchForm('code 4821'), 'code 4821');
    });
  });

  group('redact', () {
    RedactionResult r(String s) => redact(s);

    test('card: Luhn-valid number is redacted', () {
      final res = r('Card 4111 1111 1111 1111 was charged');
      expect(res.text, 'Card [CARD] was charged');
      expect(res.counts[RedactionType.card], 1);
    });
    test('card: non-Luhn 16 digits is not a card (negative)', () {
      final res = r('Ref 4111 1111 1111 1112 thanks');
      expect(res.counts[RedactionType.card], 0);
      expect(res.text, isNot(contains('[CARD]')));
    });

    test('BSB next to "BSB" is redacted', () {
      final res = r('BSB 062-000 please');
      expect(res.text, 'BSB [BSB] please');
      expect(res.counts[RedactionType.bsb], 1);
    });
    test('six digits without bsb/account nearby are kept (negative)', () {
      expect(
        r('Your order 123-456 has shipped').text,
        'Your order 123-456 has shipped',
      );
    });

    test('account number near "account" is redacted, even as acc0unt', () {
      expect(
        r('Pay into account 12345678 today').text,
        'Pay into account [ACCT] today',
      );
      expect(r('acc0unt no 98765432').text, 'acc0unt no [ACCT]');
    });
    test('"ending 4821" is redacted as [ACCT]', () {
      expect(
        r('Your card ending 4821 was used').text,
        'Your card ending [ACCT] was used',
      );
    });
    test('digits far from "account" are kept (negative)', () {
      expect(
        r('Tracking 12345678 is on its way').text,
        'Tracking 12345678 is on its way',
      );
    });

    test('Medicare number near "Medicare" is redacted', () {
      final res = r('Your Medicare card 2123 45670 1 has expired');
      expect(res.text, 'Your Medicare card [MEDICARE] has expired');
      expect(res.counts[RedactionType.medicare], 1);
    });
    test('the word Medicare alone is kept (negative)', () {
      expect(
        r('Medicare rebates have changed').text,
        'Medicare rebates have changed',
      );
    });

    test('AU phone numbers in the body are redacted', () {
      final res = r('Call 0412 345 678 or (02) 9876 5432 or +61 412 345 678');
      expect(res.text, 'Call [PHONE] or [PHONE] or [PHONE]');
      expect(res.counts[RedactionType.phone], 3);
    });
    test('money amounts are not phone numbers (negative)', () {
      expect(r(r'Pay $130000 by 5pm').text, r'Pay $130000 by 5pm');
      expect(extract(r'Pay $130000 or $1300.00').phones, isEmpty);
    });
    test('the sender line keeps its phone number (negative)', () {
      final res = r('From: 0412 345 678\nHi Mum it is me');
      expect(res.text, startsWith('From: 0412 345 678'));
      expect(res.counts[RedactionType.phone], 0);
    });

    test('names after greetings and sign-offs are redacted', () {
      expect(
        r('Hi Margaret, your parcel is here').text,
        'Hi [NAME], your parcel is here',
      );
      expect(r('Dear Mr Smith, please call').text, 'Dear [NAME], please call');
      expect(
        r('See you soon.\nRegards, John').text,
        'See you soon.\nRegards, [NAME]',
      );
    });
    test(
      '"Hi Mum", "Dear Customer" and brand sign-offs are kept (negative)',
      () {
        expect(r('Hi Mum, I lost my phone').text, 'Hi Mum, I lost my phone');
        expect(
          r('Dear Customer, your bill is ready').text,
          'Dear Customer, your bill is ready',
        );
        expect(r('Regards, CommBank').text, 'Regards, CommBank');
        expect(r('Thanks, NAB Team').text, 'Thanks, NAB Team');
      },
    );

    test('street addresses are redacted', () {
      final res = r('Deliver to 12 Rose St tomorrow');
      expect(res.text, 'Deliver to [ADDRESS] tomorrow');
      expect(r('Unit 3/45 Main Road').text, 'Unit [ADDRESS]');
    });
    test('numbers that are not addresses are kept (negative)', () {
      expect(
        r('Verify within 2 Hours please').text,
        'Verify within 2 Hours please',
      );
    });

    test('URLs and brand names are never redacted', () {
      const s = 'CommBank: see https://example.com/acc/12345678/0412345678';
      expect(r(s).text, s);
    });
  });

  group('extract', () {
    test('finds URLs with registered domain and public suffix', () {
      final ind = extract('Go to https://www.my.commbank.com.au/netbank now');
      expect(ind.urls, hasLength(1));
      expect(ind.urls.single.registeredDomain, 'commbank.com.au');
      expect(ind.urls.single.tld, 'com.au');
      expect(ind.urls.single.brandTokenInDomain, 'commbank');
    });

    test('flags punycode domains', () {
      final ind = extract('Login at http://xn--cmmbank-ufa.com/verify');
      expect(ind.urls.single.isPunycode, isTrue);
      expect(extract('see auspost.com.au').urls.single.isPunycode, isFalse);
    });

    test('short brand tokens only match a whole domain part', () {
      expect(
        extract('see nab-secure.com').urls.single.brandTokenInDomain,
        'nab',
      );
      expect(extract('see snabble.com').urls.single.brandTokenInDomain, isNull);
    });

    test('does not treat e.g. or decimals as URLs (negative)', () {
      expect(extract('Pay e.g. 4.50 now, ok.').urls, isEmpty);
    });

    test('claimed brand from obfuscated text: A.T.O and P@yID', () {
      expect(extract('The A.T.O needs a P@yID payment').claimedBrand, 'ato');
      expect(extract('Message from Australia Post').claimedBrand, 'auspost');
      expect(extract('lunch tomorrow?').claimedBrand, isNull);
    });

    test('brand_tokens.json from Builder B is merged with built-ins', () {
      final aliases = parseBrandTokens(
        '{"tokens":{"vodafone":["vodafone"],"commbank":["commbank"]}}',
      );
      expect(
        extract('Vodafone: bill due', brandAliases: aliases).claimedBrand,
        'vodafone',
      );
      expect(
        extract('Commonwealth Bank alert', brandAliases: aliases).claimedBrand,
        'commbank',
      );
      expect(parseBrandTokens('not json'), kDefaultBrandAliases);
    });

    test('detects asks', () {
      expect(
        extract('Move your money to a safe acc0unt').asks,
        contains('safe_account'),
      );
      expect(extract('Please install AnyDesk').asks, contains('remote_access'));
      expect(extract('Read me the code we sent').asks, contains('otp'));
      expect(extract('Buy Google Play cards').asks, contains('gift_card'));
      expect(extract('Buy a Google Play card').asks, contains('gift_card'));
      expect(extract('Send B1tc01n to this wallet').asks, contains('crypto'));
      expect(extract('Unpaid toll, pay now').asks, contains('payment'));
      expect(
        extract('Confirm your date of birth').asks,
        contains('personal_info'),
      );
    });

    test('no asks and no deadline in a family chat (negative)', () {
      final ind = extract("hi, lunch tomorrow? I'm fine with 12");
      expect(ind.asks, isEmpty);
      expect(ind.hasDeadline, isFalse);
      expect(ind.urls, isEmpty);
    });

    test('phones in body and sender country', () {
      final ind = extract('Call 1800 123 456 now', sender: '+44 7700 900123');
      expect(ind.phones, ['1800123456']);
      expect(ind.senderCountry, 'GB');
      expect(ind.senderIsAu, isFalse);
      final au = extract('hello', sender: '0412 345 678');
      expect(au.senderCountry, 'AU');
      expect(au.senderIsAu, isTrue);
      final alpha = extract('hello', sender: 'CommBank');
      expect(alpha.senderCountry, isNull);
      expect(alpha.senderIsAu, isFalse);
    });
  });

  group('docs/02 §1 CommBank SMS', () {
    test('extract gives the indicators shown in docs/02', () {
      final ind = extract(normalise(commbankSms), channel: Channel.sms);
      expect(ind.senderRaw, '+63 917 555 0142');
      expect(ind.senderCountry, 'PH');
      expect(ind.senderIsAu, isFalse);
      expect(ind.claimedBrand, 'commbank');
      expect(ind.urls, hasLength(1));
      final u = ind.urls.single;
      expect(u.url, 'https://commbank-secure-au.help/login');
      expect(u.registeredDomain, 'commbank-secure-au.help');
      expect(u.tld, 'help');
      expect(u.isPunycode, isFalse);
      expect(u.brandTokenInDomain, 'commbank');
      expect(ind.phones, isEmpty);
      expect(ind.asks, {'credential_login'});
      expect(ind.hasDeadline, isTrue);
    });

    test('redact matches the docs/02 example (sender kept)', () {
      final res = redact(commbankSms);
      expect(
        res.text,
        'From: +63 917 555 0142\n'
        'CommBank: Your acc0unt ending [ACCT] is SUSPENDED due to unusual activity.\n'
        'Verify within 2 hrs to avoid permanent closure: https://commbank-secure-au.help/login\n'
        '[NAME], [ADDRESS]',
      );
      expect(res.counts[RedactionType.acct], 1);
      expect(res.counts[RedactionType.name], 1);
      expect(res.counts[RedactionType.address], 1);
      expect(res.counts[RedactionType.phone], 0);
    });
  });
}

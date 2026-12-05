import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/text_tricks.dart';

void main() {
  group('punycode', () {
    // Expected values from Python's reference codec.
    test('decodes RFC 3492 labels', () {
      expect(punycodeDecode('mnchen-3ya'), 'münchen');
      expect(punycodeDecode('cmmbank-8of'), 'cοmmbank'); // Greek ο
      expect(punycodeDecode('pple-43d'), 'аpple'); // Cyrillic а
    });

    test('decodeHost decodes only xn-- labels', () {
      expect(decodeHost('XN--CMMBANK-8OF.com.au'), 'cοmmbank.com.au');
      expect(decodeHost('www.commbank.com.au'), 'www.commbank.com.au');
    });

    test('bad punycode is kept as-is, not a crash', () {
      expect(decodeHost('xn--!!!.com'), 'xn--!!!.com');
      expect(() => punycodeDecode('a-é'), throwsFormatException);
    });

    test('hasPunycode', () {
      expect(hasPunycode('xn--nb-7kc.com.au'), isTrue);
      expect(hasPunycode('nab.com.au'), isFalse);
    });
  });

  group('skeleton', () {
    test('collapses homoglyphs and letter tricks', () {
      expect(skeleton('cοmmbank'), 'commbank'); // Greek ο
      expect(skeleton('аpple'), 'apple'); // Cyrillic а
      expect(skeleton('c0mmbank'), 'commbank');
      expect(skeleton('cornmbank'), 'commbank');
      expect(skeleton('vvestpac'), 'westpac');
      expect(skeleton('PAYPAL'), 'paypal');
    });

    test('leaves ordinary text alone', () {
      expect(skeleton('telstra.com.au'), 'telstra.com.au');
    });
  });

  group('levenshtein', () {
    test('distances', () {
      expect(levenshtein('commbank', 'commbank'), 0);
      expect(levenshtein('commbank', 'comnbank'), 1);
      expect(levenshtein('commbank', 'cmmbnk'), 2);
      expect(levenshtein('', 'abc'), 3);
    });

    test('stops early past max', () {
      expect(levenshtein('commbank.com.au', 'evil.help', max: 2), 3);
    });
  });
}

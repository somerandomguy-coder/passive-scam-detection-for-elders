import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

void main() {
  group('parsePhone', () {
    test('overseas number gets its country', () {
      final p = parsePhone('+63 917 555 0142')!;
      expect(p.country, 'PH');
      expect(p.isInternational, isTrue);
      expect(p.isAu, isFalse);
    });

    test('0011 prefix is international', () {
      expect(parsePhone('0011 44 20 7946 0000')!.country, 'GB');
    });

    test('AU types', () {
      expect(parsePhone('0412 345 678')!.auType, AuNumberType.mobile);
      expect(parsePhone('(02) 9876 5432')!.auType, AuNumberType.landline);
      expect(parsePhone('13 22 21')!.auType, AuNumberType.local13);
      expect(parsePhone('1300 650 410')!.auType, AuNumberType.local1300);
      expect(parsePhone('1800 595 160')!.auType, AuNumberType.freecall1800);
      expect(parsePhone('1900 123 456')!.auType, AuNumberType.premium19);
    });

    test('+61 is Australian, not international', () {
      final p = parsePhone('+61 412 345 678')!;
      expect(p.isAu, isTrue);
      expect(p.isInternational, isFalse);
      expect(p.national, '0412345678');
      expect(p.auType, AuNumberType.mobile);
    });

    test('unknown calling code is still overseas', () {
      final p = parsePhone('+999 1234 5678')!;
      expect(p.isInternational, isTrue);
      expect(p.isAu, isFalse);
    });

    test('alphanumeric sender IDs and junk are not phone numbers', () {
      expect(parsePhone('CommBank'), isNull);
      expect(parsePhone(''), isNull);
      expect(parsePhone('123'), isNull);
      expect(parsePhone(null), isNull);
    });

    test('samePhone ignores formatting and +61', () {
      expect(samePhone('+61 13 2221', '13 2221'), isTrue);
      expect(samePhone('+61 412 345 678', '0412345678'), isTrue);
      expect(samePhone('13 2221', '13 2265'), isFalse);
    });
  });

  group('PhoneChecker', () {
    late PhoneChecker checker;

    setUpAll(() {
      checker = PhoneChecker(OfficialDirectory.fromJson(
          File('assets/data/directory/entities.json').readAsStringSync()));
    });

    test('AU brand from an overseas number → F_FOREIGN_SENDER_FOR_AU_BRAND', () {
      final hits = checker.checkSync(const Indicators(
          claimedBrand: 'commbank', senderRaw: '+63 917 555 0142'));
      expect(hits.single.id, 'F_FOREIGN_SENDER_FOR_AU_BRAND');
      expect(hits.single.points, 3);
      expect(hits.single.plain, contains('CommBank'));
    });

    test('uses senderCountry when the raw sender is not a number', () {
      final hits = checker.checkSync(const Indicators(
          claimedBrand: 'ato', senderRaw: 'ATO-Info', senderCountry: 'IN'));
      expect(hits.single.id, 'F_FOREIGN_SENDER_FOR_AU_BRAND');
    });

    test('AU sender → no foreign hit', () {
      expect(
          checker.checkSync(const Indicators(
              claimedBrand: 'commbank', senderRaw: '0412 345 678')),
          isEmpty);
    });

    test('no claimed brand → nothing', () {
      expect(checker.checkSync(const Indicators(senderRaw: '+63 917 555 0142')),
          isEmpty);
    });

    test('caller ID matching the bank never lowers risk', () {
      final hits = checker.checkSync(const Indicators(
          claimedBrand: 'commbank', senderRaw: '+61 13 2221'));
      final h = hits.single;
      expect(h.id, 'F_CALLER_NUMBER_MATCHES');
      expect(h.points, 0);
      expect(h.offsets, isEmpty); // AGENTS.md rule 7
      expect(h.plain, contains('fake'));
      expect(h.plain.toLowerCase(), isNot(contains('safe')));
    });
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sat_core/sat_core.dart';

const _ok = '[{"Status":"Success","PostOffice":['
    '{"Name":"Manekbag","District":"Ahmedabad","State":"Gujarat"},'
    '{"Name":"Azad Society","District":"Ahmedabad","State":"Gujarat"},'
    '{"Name":"Manekbag","District":"Ahmedabad","State":"Gujarat"}]}]';

void main() {
  group('isValid', () {
    test('six digits not starting with 0', () {
      expect(PincodeLookup.isValid('380015'), isTrue);
      expect(PincodeLookup.isValid('110001'), isTrue);
    });

    test('rejects bad input', () {
      for (final p in [
        '012345',
        '38001',
        '3800155',
        '38001a',
        '',
        ' 380015',
        '380 015'
      ]) {
        expect(PincodeLookup.isValid(p), isFalse, reason: p);
      }
    });
  });

  group('parse', () {
    test('success: city, state, sorted unique areas', () {
      final info = PincodeLookup.parse('380015', _ok)!;
      expect(info.city, 'Ahmedabad');
      expect(info.state, 'Gujarat');
      expect(info.areas, ['Azad Society', 'Manekbag']);
    });

    test('error status or no post offices', () {
      expect(
          PincodeLookup.parse(
              '999999', '[{"Status":"Error","PostOffice":null}]'),
          isNull);
      expect(
          PincodeLookup.parse(
              '999999', '[{"Status":"Success","PostOffice":[]}]'),
          isNull);
      expect(PincodeLookup.parse('999999', '[]'), isNull);
      expect(PincodeLookup.parse('999999', '{}'), isNull);
    });

    test('blank names are dropped and fields trimmed', () {
      const body = '[{"Status":"Success","PostOffice":['
          '{"Name":"  ","District":" Surat ","State":" Gujarat "},'
          '{"Name":null,"District":"Surat","State":"Gujarat"},'
          '{"Name":"Adajan","District":"Surat","State":"Gujarat"}]}]';
      final info = PincodeLookup.parse('395009', body)!;
      expect(info.city, 'Surat');
      expect(info.state, 'Gujarat');
      expect(info.areas, ['Adajan']);
    });

    test('missing district/state become empty strings', () {
      final info = PincodeLookup.parse(
          '395009', '[{"Status":"Success","PostOffice":[{"Name":"A"}]}]')!;
      expect(info.city, '');
      expect(info.state, '');
    });

    test('invalid JSON throws (lookup catches it)', () {
      expect(() => PincodeLookup.parse('1', '<html>'), throwsFormatException);
    });
  });

  group('lookup', () {
    late int calls;
    void serve(FutureOr<http.Response> Function(http.Request) handler) {
      calls = 0;
      PincodeLookup.client = MockClient((r) async {
        calls++;
        return handler(r);
      });
    }

    test('invalid pincode makes no request', () async {
      serve((_) => http.Response(_ok, 200));
      expect(await PincodeLookup.lookup('012345'), isNull);
      expect(calls, 0);
    });

    test('success is cached', () async {
      serve((_) => http.Response(_ok, 200));
      expect((await PincodeLookup.lookup('380001'))!.city, 'Ahmedabad');
      expect((await PincodeLookup.lookup('380001'))!.city, 'Ahmedabad');
      expect(calls, 1);
    });

    test('unknown pincode is cached as null', () async {
      serve(
          (_) => http.Response('[{"Status":"Error","PostOffice":null}]', 200));
      expect(await PincodeLookup.lookup('999998'), isNull);
      expect(await PincodeLookup.lookup('999998'), isNull);
      expect(calls, 1);
    });

    test('server error returns null and is not cached', () async {
      serve((_) => http.Response('down', 503));
      expect(await PincodeLookup.lookup('380002'), isNull);
      expect(await PincodeLookup.lookup('380002'), isNull);
      expect(calls, 2);
    });

    test('network failure returns null and allows retry', () async {
      serve((_) => throw http.ClientException('Failed host lookup'));
      expect(await PincodeLookup.lookup('380003'), isNull);
      serve((_) => http.Response(_ok, 200));
      expect((await PincodeLookup.lookup('380003'))!.city, 'Ahmedabad');
    });

    test('garbage body returns null', () async {
      serve((_) => http.Response('<html>oops</html>', 200));
      expect(await PincodeLookup.lookup('380004'), isNull);
    });
  });
}

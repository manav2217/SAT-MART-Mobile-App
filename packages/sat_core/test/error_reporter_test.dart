import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  final sent = <Map<String, dynamic>>[];
  setUp(() {
    ErrorReporter.resetForTest();
    sent.clear();
    errorLogSink = (_) {};
    ErrorReporter.sender = (p) async => sent.add(p);
  });
  tearDown(() {
    ErrorReporter.resetForTest();
    errorLogSink = null;
  });

  group('redact', () {
    test('removes emails, phone numbers, keys and tokens', () {
      final out = ErrorReporter.redact(
          'user ravi.k@gmail.com phone +91 98765 43210 key sb_publishable_AbCdEfGhIjKlMnOpQrStUvWxYz123456 '
          'jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.abc');
      expect(out, isNot(contains('ravi')));
      expect(out, isNot(contains('98765')));
      expect(out, isNot(contains('sb_publishable')));
      expect(out, isNot(contains('eyJ')));
      expect(out, contains('<email>'));
      expect(out, contains('<number>'));
    });

    test('keeps useful technical details', () {
      final out = ErrorReporter.redact(
          'PostgrestException: code=42501 message=permission denied for table items');
      expect(out, contains('code=42501'));
      expect(out, contains('permission denied for table items'));
    });

    test('short numbers like prices and status codes stay', () {
      expect(ErrorReporter.redact('status=500 total=1299'),
          'status=500 total=1299');
    });
  });

  group('report', () {
    test('nothing is sent before install', () async {
      logError(Exception('x'));
      await Future<void>.delayed(Duration.zero);
      expect(sent, isEmpty);
    });

    test('logged errors are sent with app, location and platform', () async {
      ErrorReporter.install(app: 'customer', version: '1.0.0+3');
      logError(StateError('bad state'), null, 'checkout');
      await Future<void>.delayed(Duration.zero);
      expect(sent.single['p_app'], 'customer');
      expect(sent.single['p_location'], 'checkout');
      expect(sent.single['p_app_version'], '1.0.0+3');
      expect(sent.single['p_message'], contains('bad state'));
      expect(sent.single['p_platform'], isNotEmpty);
    });

    test('offline errors are not sent', () async {
      ErrorReporter.install(app: 'customer');
      logError(TimeoutException('slow'));
      logError(Exception('SocketException: Failed host lookup'));
      await Future<void>.delayed(Duration.zero);
      expect(sent, isEmpty);
    });

    test('the same message is sent once per session', () async {
      ErrorReporter.install(app: 'dashboard');
      for (var i = 0; i < 3; i++) {
        logError(Exception('same'));
      }
      await Future<void>.delayed(Duration.zero);
      expect(sent, hasLength(1));
    });

    test('at most 20 reports per session', () async {
      ErrorReporter.install(app: 'dashboard');
      for (var i = 0; i < 50; i++) {
        logError(Exception('error number $i'));
      }
      await Future<void>.delayed(Duration.zero);
      expect(sent, hasLength(ErrorReporter.maxPerSession));
    });

    test('a failing upload is ignored', () async {
      ErrorReporter.install(app: 'customer');
      ErrorReporter.sender = (_) async => throw Exception('offline');
      logError(Exception('boom'));
      await Future<void>.delayed(Duration.zero);
      // No exception escapes and nothing loops.
    });

    test('empty version becomes null', () async {
      ErrorReporter.install(app: 'customer', version: '');
      logError(Exception('v'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.single['p_app_version'], isNull);
    });
  });
}

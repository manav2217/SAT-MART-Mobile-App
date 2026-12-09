import 'dart:async';

import 'package:dio/dio.dart' show RequestOptions, Response;
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthRetryableFetchException;

void main() {
  final logged = <String>[];
  setUp(() {
    logged.clear();
    errorLogSink = logged.add;
  });
  tearDown(() => errorLogSink = null);

  group('network errors', () {
    final cases = <String, Object>{
      'dns': Exception("SocketException: Failed host lookup: 'x.supabase.co'"),
      'refused': Exception('Connection refused'),
      'reset': Exception('Connection reset by peer'),
      'closed': Exception('Connection closed before full header was received'),
      'unreachable': Exception('Network is unreachable'),
      'web xhr': Exception('XMLHttpRequest error.'),
      'web fetch': Exception('TypeError: Failed to fetch'),
      'timeout': TimeoutException('slow'),
      'auth retry': AuthRetryableFetchException(),
    };
    cases.forEach((name, e) {
      test(name, () {
        expect(isNetworkError(e), isTrue);
        expect(friendlyError(e), offlineMessage);
      });
    });

    test('server answers are not network errors', () {
      expect(isNetworkError(const AuthException('Invalid login credentials')),
          isFalse);
      expect(isNetworkError(Exception('boom')), isFalse);
    });
  });

  group('auth errors', () {
    test('SMS provider failure', () {
      expect(
          friendlyError(const AuthException(
              'Error sending confirmation OTP to provider: auth account AC000 does not exist')),
          contains("couldn't send an OTP"));
      expect(friendlyError(const AuthException('Error sending SMS')),
          contains("couldn't send an OTP"));
    });

    test('wrong or expired OTP', () {
      expect(
          friendlyError(const AuthException('Token has expired or is invalid')),
          contains('OTP is incorrect'));
      expect(friendlyError(const AuthException('x', code: 'otp_expired')),
          contains('OTP is incorrect'));
    });

    test('wrong dashboard password', () {
      expect(friendlyError(const AuthException('Invalid login credentials')),
          'Wrong email or password.');
      expect(
          friendlyError(const AuthException('x', code: 'invalid_credentials')),
          'Wrong email or password.');
    });

    test('rate limits', () {
      expect(friendlyError(const AuthException('x', statusCode: '429')),
          tooManyAttemptsMessage);
      expect(friendlyError(const AuthException('Email rate limit exceeded')),
          tooManyAttemptsMessage);
      expect(
          friendlyError(
              const AuthException('x', code: 'over_sms_send_rate_limit')),
          tooManyAttemptsMessage);
    });

    test('other known messages', () {
      expect(friendlyError(const AuthException('Email not confirmed')),
          contains('confirm your email'));
      expect(friendlyError(const AuthException('Invalid phone number format')),
          contains('valid 10-digit'));
      expect(
          friendlyError(
              const AuthException('Invalid Refresh Token: Not Found')),
          sessionExpiredMessage);
    });

    test('unknown auth errors are generic', () {
      expect(
          friendlyError(const AuthException('Database error saving new user')),
          'Sign-in failed. Please try again.');
    });
  });

  group('other errors', () {
    test('user-facing messages are shown as is', () {
      expect(friendlyError(const UserFacingException('Pick a photo')),
          'Pick a photo');
    });

    test('anything else is generic', () {
      expect(friendlyError(const FormatException('bad json <html>')),
          genericErrorMessage);
      expect(friendlyError(StateError('null check')), genericErrorMessage);
      expect(friendlyError('a string'), genericErrorMessage);
    });
  });

  group('logging', () {
    test('full details go to the log, not the message', () {
      const e = AuthException('Phone number +919876543210 is invalid',
          statusCode: '400', code: 'validation_failed');
      final msg = friendlyError(e, where: 'sign in');
      expect(msg, isNot(contains('9876543210')));
      expect(logged.single, contains('sign in'));
      expect(logged.single, contains('code=validation_failed'));
      expect(logged.single, contains('9876543210'));
    });

    test('the same error object is logged once (rebuilds)', () {
      final e = Exception('x');
      friendlyError(e);
      friendlyError(e);
      friendlyError(e);
      expect(logged, hasLength(1));
      friendlyError(Exception('y'));
      expect(logged, hasLength(2));
    });

    test('userMessageFor does not log', () {
      userMessageFor(Exception('quiet'));
      expect(logged, isEmpty);
    });

    test('each exception type logs its fields', () {
      logError(const AuthException('m', statusCode: '400', code: 'c'));
      expect(logged[0], contains('status=400 code=c'));
    });
  });

  group('what an error report says', () {
    test('an API answer: status, code and request id, never its detail', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/v1/orders', method: 'POST'),
        response: Response(
          requestOptions: RequestOptions(path: '/v1/orders'),
          statusCode: 409,
          data: {
            'code': 'order.pincode_not_served',
            'title': 'We do not deliver there',
            'detail': 'Asha Patel, 12 Station Road is outside the area',
            'request_id': 'req-1',
          },
        ),
      );
      final line = reportLine(e);
      expect(line, contains('POST /v1/orders'));
      expect(line, contains('status=409 code=order.pincode_not_served'));
      expect(line, contains('request=req-1'));
      expect(line, isNot(contains('Asha')));
      expect(line, isNot(contains('deliver')));
    });

    test('sign-in errors: status and code, not the message', () {
      const e = AuthException('Phone +919876543210 is invalid',
          statusCode: '400', code: 'validation_failed');
      expect(reportLine(e), 'AuthException status=400 code=validation_failed');
    });

    test('programming errors: the first line only, and where', () {
      final line = reportLine(
          const FormatException('Unexpected character\nAsha'),
          StackTrace.fromString('#0 f (package:customer_app/cart.dart:63:5)'));
      expect(line,
          'FormatException: FormatException: Unexpected character at package:customer_app/cart.dart:63');
    });

    test('anything else: only its type', () {
      expect(reportLine('Razorpay said: card 4111 declined'), 'String');
    });
  });
}

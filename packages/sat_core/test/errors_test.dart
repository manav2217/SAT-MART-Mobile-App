import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        AuthException,
        AuthRetryableFetchException,
        FunctionException,
        PostgrestException,
        StorageException;

void main() {
  final logged = <String>[];
  setUp(() {
    logged.clear();
    errorLogSink = logged.add;
  });
  tearDown(() => errorLogSink = null);

  PostgrestException pg(String code, [String message = 'raw db text']) =>
      PostgrestException(message: message, code: code, details: 'd', hint: 'h');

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
      expect(isNetworkError(pg('23505')), isFalse);
      expect(isNetworkError(Exception('boom')), isFalse);
    });
  });

  group('database (PostgREST) errors', () {
    test('our own raise exception messages pass through', () {
      expect(friendlyError(pg('P0001', 'Your cart is empty')),
          'Your cart is empty');
      expect(friendlyError(pg('P0001', 'Only 2 left of Tata Salt')),
          'Only 2 left of Tata Salt');
    });

    test('"Not allowed" from SQL becomes the permission message', () {
      expect(friendlyError(pg('P0001', 'Not allowed')), permissionMessage);
    });

    test('row-level security and permission errors', () {
      expect(
          friendlyError(pg('42501',
              'new row violates row-level security policy for table "items"')),
          permissionMessage);
      expect(friendlyError(pg('', 'permission denied for table orders')),
          permissionMessage);
    });

    test('expired session', () {
      expect(friendlyError(pg('PGRST301')), sessionExpiredMessage);
      expect(friendlyError(pg('PGRST303')), sessionExpiredMessage);
      expect(friendlyError(pg('', 'JWT expired')), sessionExpiredMessage);
    });

    test('constraint errors get plain-language messages', () {
      expect(friendlyError(pg('23505')), contains('already exists'));
      expect(friendlyError(pg('23503')), contains("can't be changed"));
      for (final c in ['23502', '23514', '22P02', '22003', '22001']) {
        expect(friendlyError(pg(c)), invalidDetailsMessage, reason: c);
      }
    });

    test('not found and timeouts', () {
      expect(friendlyError(pg('PGRST116')), contains("couldn't find"));
      expect(friendlyError(pg('57014')), contains('too long'));
    });

    test('unknown codes never show raw database text', () {
      final msg = friendlyError(pg('XX000',
          'relation "public.secret_table" does not exist at character 15'));
      expect(msg, genericErrorMessage);
      expect(msg, isNot(contains('secret_table')));
    });

    test('null code is handled', () {
      expect(friendlyError(const PostgrestException(message: 'weird')),
          genericErrorMessage);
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

  group('storage errors', () {
    test('too large', () {
      expect(
          friendlyError(
              StorageException('Payload too large', statusCode: '413')),
          contains('too large'));
      expect(
          friendlyError(
              StorageException('The object exceeded the maximum allowed size')),
          contains('too large'));
    });

    test('wrong type', () {
      expect(
          friendlyError(StorageException(
              'mime type image/heic is not supported',
              statusCode: '415')),
          contains('not supported'));
    });

    test('permission (the old upsert bug)', () {
      expect(
          friendlyError(StorageException(
              'new row violates row-level security policy',
              statusCode: '403')),
          permissionMessage);
      expect(friendlyError(StorageException('Unauthorized', statusCode: '401')),
          permissionMessage);
    });

    test('duplicate and unknown', () {
      expect(
          friendlyError(StorageException('The resource already exists',
              statusCode: '409')),
          contains('Could not save the photo'));
      expect(friendlyError(StorageException('Internal', statusCode: '500')),
          'Could not upload the photo. Please try again.');
    });

    test('null status code is handled', () {
      expect(friendlyError(StorageException('???')),
          'Could not upload the photo. Please try again.');
    });
  });

  group('edge function errors', () {
    test('4xx messages from our functions pass through', () {
      expect(
          friendlyError(const FunctionException(
              status: 400, details: {'error': 'Your cart is empty'})),
          'Your cart is empty');
    });

    test('5xx details stay hidden', () {
      final msg = friendlyError(const FunctionException(
          status: 500, details: {'error': 'Missing secret RAZORPAY_KEY_ID'}));
      expect(msg, isNot(contains('RAZORPAY')));
      expect(msg, contains('on our side'));
    });

    test('401 and 429', () {
      expect(friendlyError(const FunctionException(status: 401)),
          sessionExpiredMessage);
      expect(friendlyError(const FunctionException(status: 429)),
          tooManyAttemptsMessage);
    });

    test('4xx without a usable message', () {
      expect(
          friendlyError(const FunctionException(status: 400, details: 'text')),
          contains('on our side'));
      expect(
          friendlyError(
              const FunctionException(status: 404, details: {'error': 42})),
          contains('on our side'));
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
      final e = pg('42501', 'violates row-level security on "items"');
      final msg = friendlyError(e, where: 'save item');
      expect(msg, isNot(contains('items')));
      expect(logged.single, contains('save item'));
      expect(logged.single, contains('code=42501'));
      expect(logged.single, contains('row-level security'));
      expect(logged.single, contains('hint=h'));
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
      logError(StorageException('m', statusCode: '403', error: 'e'));
      logError(
          const FunctionException(status: 502, reasonPhrase: 'Bad Gateway'));
      expect(logged[0], contains('status=400 code=c'));
      expect(logged[1], contains('status=403 error=e'));
      expect(logged[2], contains('status=502 reason=Bad Gateway'));
    });
  });
}

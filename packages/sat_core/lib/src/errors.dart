import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'api/api_client.dart';
import 'config.dart';

/// An error whose [message] is written for customers/staff and can be shown
/// on screen as is (e.g. "Please choose a JPG or PNG photo").
class UserFacingException implements Exception {
  final String message;
  const UserFacingException(this.message);
  @override
  String toString() => message;
}

/// Generic fallback shown when we don't have a better message.
const genericErrorMessage = 'Something went wrong. Please try again.';
const permissionMessage =
    "You don't have permission to do this. Please sign in again.";
const sessionExpiredMessage = 'Your session has expired. Please sign in again.';
const tooManyAttemptsMessage =
    'Too many attempts. Please wait a few minutes and try again.';
const invalidDetailsMessage =
    'Some details are not valid. Please check and try again.';
const serverErrorMessage =
    'Something went wrong on our side. Please try again.';

/// Hook for tests (and a future crash reporter). Receives every logged error.
@visibleForTesting
void Function(String line)? errorLogSink;

/// Called for every logged error (see ErrorReporter) with [reportLine]: a
/// short summary that leaves out free text from the API or other services.
void Function(Object error, String summary, String? where)? onErrorLogged;

Object? _lastLogged;

/// Writes the full technical details of [e] to the debug console. Release
/// builds print nothing: anything on a phone's log can be read over a cable.
/// Never shown to users.
void logError(Object e, [StackTrace? stack, String? where]) {
  // Error views call friendlyError() in build(); log each error object once.
  if (identical(e, _lastLogged)) return;
  _lastLogged = e;
  final b = StringBuffer('[SAT ERROR]');
  if (where != null) b.write(' ($where)');
  b.write(' ${e.runtimeType}: ');
  final api = e is DioException ? ApiException.from(e) : null;
  if (api != null) {
    b.write('${(e as DioException).requestOptions.method} '
        '${e.requestOptions.path} status=${api.status} code=${api.code} '
        'title=${api.title} detail=${api.detail} request=${api.requestId}');
  } else if (e is DioException) {
    b.write('${e.requestOptions.method} ${e.requestOptions.path} '
        'type=${e.type.name} error=${e.error}');
  } else if (e is AuthException) {
    b.write('status=${e.statusCode} code=${e.code} message=${e.message}');
  } else {
    b.write(e);
  }
  final line = b.toString();
  final sink = errorLogSink;
  if (sink != null) {
    sink(line);
  } else if (kDebugMode) {
    debugPrint(line);
    if (stack != null) debugPrint(stack.toString());
  }
  final hook = onErrorLogged;
  if (hook != null) {
    try {
      hook(e, reportLine(e, stack), where);
    } catch (_) {
      // Reporting must never break the app.
    }
  }
}

/// What is sent about [e] in an error report: the kind of error, status and
/// code, the request id the API logs under, and where in the code it
/// happened. Not the API's `detail`, a payment provider's message or other
/// free text, which may name the customer or their address.
String reportLine(Object e, [StackTrace? stack]) {
  final b = StringBuffer(e.runtimeType.toString());
  final api = e is DioException ? ApiException.from(e) : null;
  if (e is DioException) {
    b.write(' ${e.requestOptions.method} ${e.requestOptions.path}');
    b.write(api == null
        ? ' type=${e.type.name}'
        : ' status=${api.status} code=${api.code} request=${api.requestId}');
  } else if (e is ApiException) {
    b.write(' status=${e.status} code=${e.code} request=${e.requestId}');
  } else if (e is AuthException) {
    b.write(' status=${e.statusCode} code=${e.code}');
  } else if (e is Error || e is Exception) {
    // A programming error: its message is written by developers. Only the
    // first line, as some (FormatException) add the text they choke on.
    final text = e.toString().split('\n').first;
    b.write(': ${text.length > 120 ? text.substring(0, 120) : text}');
  }
  final frame = stack == null ? null : _topFrame(stack);
  if (frame != null) b.write(' at $frame');
  return b.toString();
}

/// The first frame of our own code, e.g. "package:customer_app/cart.dart:63".
String? _topFrame(StackTrace stack) {
  final match = RegExp(r'\((package:[^)]+?):(\d+)(?::\d+)?\)')
      .allMatches(stack.toString())
      .where((m) => !m.group(1)!.startsWith('package:flutter/'))
      .firstOrNull;
  return match == null ? null : '${match.group(1)}:${match.group(2)}';
}

/// Logs [e] with full details and returns a short, friendly message for the UI.
/// Database codes, table names, HTTP statuses etc. never reach the screen.
String friendlyError(Object e, {StackTrace? stack, String? where}) {
  logError(e, stack, where);
  return userMessageFor(e);
}

/// The friendly message for [e], without logging. Prefer [friendlyError].
String userMessageFor(Object e) {
  if (e is UserFacingException) return e.message;
  if (isNetworkError(e)) return offlineMessage;
  if (e is ApiException) return _api(e);
  if (e is DioException) {
    final api = ApiException.from(e);
    return api == null ? genericErrorMessage : _api(api);
  }
  if (e is AuthException) return _auth(e);
  return genericErrorMessage;
}

/// The API writes `title` and `detail` for people ("Tata Salt is out of
/// stock"), so 4xx answers are shown as they are. Anything about the server
/// itself stays in the logs.
String _api(ApiException e) {
  if (e.status == 401) return sessionExpiredMessage;
  if (e.status == 403) return permissionMessage;
  if (e.status == 429) return tooManyAttemptsMessage;
  if (e.status >= 500 || e.status < 400) return serverErrorMessage;
  // The app sent something malformed: its own bug, not the customer's typing.
  if (e.code == 'request.invalid' || e.code == 'request.invalid_cursor') {
    return invalidDetailsMessage;
  }
  // A proxy or gateway answered, not the API.
  if (e.code.startsWith('http.')) return genericErrorMessage;
  final detail = e.detail;
  if (detail == null) return e.title;
  final stop = RegExp(r'[.!?]$').hasMatch(e.title) ? '' : '.';
  return '${e.title}$stop $detail';
}

String _auth(AuthException e) {
  final m = e.message.toLowerCase();
  final code = e.code ?? '';
  if (e.statusCode == '429' ||
      m.contains('rate limit') ||
      code.contains('rate_limit')) {
    return tooManyAttemptsMessage;
  }
  // SMS provider failures (e.g. Twilio) are not the customer's fault.
  if (m.contains('sending') && (m.contains('otp') || m.contains('sms'))) {
    return "We couldn't send an OTP to this number right now. Please try again later.";
  }
  if (m.contains('token has expired or is invalid') || code == 'otp_expired') {
    return 'That OTP is incorrect or has expired. Please try again.';
  }
  if (m.contains('invalid login credentials') ||
      code == 'invalid_credentials') {
    return 'Wrong email or password.';
  }
  if (m.contains('email not confirmed')) {
    return 'Please confirm your email address first.';
  }
  if (m.contains('phone') && m.contains('invalid')) {
    return 'Please enter a valid 10-digit mobile number.';
  }
  if (m.contains('refresh token') || m.contains('session')) {
    return sessionExpiredMessage;
  }
  return 'Sign-in failed. Please try again.';
}

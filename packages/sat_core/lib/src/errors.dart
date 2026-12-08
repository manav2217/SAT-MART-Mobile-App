import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// Called for every logged error in addition to the log (see ErrorReporter).
void Function(Object error, String line, String? where)? onErrorLogged;

Object? _lastLogged;

/// Writes the full technical details of [e] to the logs (logcat, Xcode, or the
/// browser console). Never shown to users.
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
  } else if (e is PostgrestException) {
    b.write('code=${e.code} message=${e.message} details=${e.details} hint=${e.hint}');
  } else if (e is AuthException) {
    b.write('status=${e.statusCode} code=${e.code} message=${e.message}');
  } else if (e is StorageException) {
    b.write('status=${e.statusCode} error=${e.error} message=${e.message}');
  } else if (e is FunctionException) {
    b.write('status=${e.status} reason=${e.reasonPhrase} details=${e.details}');
  } else {
    b.write(e);
  }
  final line = b.toString();
  final sink = errorLogSink;
  if (sink != null) {
    sink(line);
  } else {
    debugPrint(line);
    if (stack != null) debugPrint(stack.toString());
  }
  final hook = onErrorLogged;
  if (hook != null) {
    try {
      hook(e, line, where);
    } catch (_) {
      // Reporting must never break the app.
    }
  }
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
  if (e is PostgrestException) return _postgrest(e);
  if (e is AuthException) return _auth(e);
  if (e is StorageException) return _storage(e);
  if (e is FunctionException) return _function(e);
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

String _postgrest(PostgrestException e) {
  final code = e.code ?? '';
  final msg = e.message.toLowerCase();
  // `raise exception '...'` in our SQL functions: messages written for users.
  if (code == 'P0001') {
    return e.message == 'Not allowed' ? permissionMessage : e.message;
  }
  if (code == '42501' || msg.contains('row-level security') ||
      msg.contains('permission denied')) {
    return permissionMessage;
  }
  if (code == 'PGRST301' || code == 'PGRST303' || msg.contains('jwt expired')) {
    return sessionExpiredMessage;
  }
  if (code == 'PGRST116') {
    return "We couldn't find that. It may have been removed.";
  }
  switch (code) {
    case '23505':
      return 'This already exists. Please use a different name or value.';
    case '23503':
      return "This can't be changed because other records use it.";
    case '23502':
    case '23514':
    case '22P02':
    case '22003':
    case '22001':
      return invalidDetailsMessage;
    case '57014':
      return 'That took too long. Please try again.';
  }
  return genericErrorMessage;
}

String _auth(AuthException e) {
  final m = e.message.toLowerCase();
  final code = e.code ?? '';
  if (e.statusCode == '429' || m.contains('rate limit') ||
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

String _storage(StorageException e) {
  final status = e.statusCode ?? '';
  final m = e.message.toLowerCase();
  if (status == '413' || m.contains('too large') ||
      m.contains('maximum allowed size')) {
    return 'This photo is too large. Please choose one smaller than 5 MB.';
  }
  if (status == '415' || m.contains('mime type')) {
    return 'This file type is not supported. Please use a JPG or PNG photo.';
  }
  if (status == '401' || status == '403' || m.contains('row-level security') ||
      m.contains('unauthorized')) {
    return permissionMessage;
  }
  if (status == '409' || m.contains('already exists')) {
    return 'Could not save the photo. Please try again.';
  }
  return 'Could not upload the photo. Please try again.';
}

String _function(FunctionException e) {
  // Our edge functions answer 4xx with a user-facing {"error": "..."}.
  // 5xx details are internal and stay in the logs.
  final d = e.details;
  if (e.status == 401) return sessionExpiredMessage;
  if (e.status == 429) return tooManyAttemptsMessage;
  if (e.status >= 400 && e.status < 500 && d is Map && d['error'] is String) {
    return d['error'] as String;
  }
  return 'Something went wrong on our side. Please try again.';
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api/api_client.dart';
import 'api/gen/exports.dart' as gen;
import 'config.dart';
import 'errors.dart';

/// Sends short, anonymised error reports to the API (`POST /v1/app-errors`),
/// so problems on customers'
/// phones can be seen without a cable or a third-party crash service.
///
/// - Only a summary is sent (see [reportLine]): no free text from the API or
///   payment provider. Phone numbers, emails and keys are also removed.
/// - "No internet" errors are not sent (they are expected and can't be sent anyway).
/// - The same error is sent once per app session, at most 20 reports per session.
/// - A failure to send is ignored, never logged again (no loops).
class ErrorReporter {
  static const maxPerSession = 20;

  static String? _app;
  static String? _version;
  static int _sent = 0;
  static final Set<String> _seen = {};

  /// Where reports go. Replaced in tests.
  @visibleForTesting
  static Future<void> Function(Map<String, dynamic> params) sender = _send;

  static Future<void> _send(Map<String, dynamic> p) =>
      api.diagnostics.reportAppError(
        body: gen.AppErrorIn(
          app: gen.DeviceApp.fromJson(p['p_app']),
          message: p['p_message'] as String,
          location: p['p_location'] as String?,
          platform: p['p_platform'] as String?,
          appVersion: p['p_app_version'] as String?,
          storeId: AppConfig.storeId.isEmpty ? null : AppConfig.storeId,
        ),
      );

  /// Call once at startup. [app] is 'customer' or 'dashboard'.
  /// [version] defaults to the APP_VERSION build setting (--dart-define).
  static void install({required String app, String? version}) {
    _app = app;
    _version = version ?? const String.fromEnvironment('APP_VERSION');
    onErrorLogged = report;

    // Crashes in widgets and uncaught async errors.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      logError(details.exception, details.stack, 'flutter');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      logError(error, stack, 'uncaught');
      return true;
    };
  }

  /// Hook for [onErrorLogged]. Public for tests.
  @visibleForTesting
  static void report(Object error, String line, String? where) {
    final app = _app;
    if (app == null || isNetworkError(error)) return;
    final message = redact(line);
    if (_sent >= maxPerSession || !_seen.add(message)) return;
    _sent++;
    unawaited(sender({
      'p_app': app,
      'p_message': message,
      'p_location': where,
      'p_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'p_app_version': (_version?.isEmpty ?? true) ? null : _version,
    }).catchError((Object _) {}));
  }

  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final _jwt = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]*');
  static final _longToken = RegExp(r'\b[A-Za-z0-9_\-:]{32,}\b');
  static final _digits = RegExp(r'\+?\d[\d\s-]{8,}\d');

  /// Removes personal data and secrets from an error line.
  @visibleForTesting
  static String redact(String s) => s
      .replaceAll(_jwt, '<token>')
      .replaceAll(_email, '<email>')
      .replaceAll(_longToken, '<id>')
      .replaceAll(_digits, '<number>');

  @visibleForTesting
  static void resetForTest() {
    _app = null;
    _version = null;
    _sent = 0;
    _seen.clear();
    onErrorLogged = null;
  }
}

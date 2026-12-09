import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api/api_client.dart';
import 'session_storage.dart';

/// Values come from `--dart-define-from-file=config/env.json`.
/// See config/env.example.json.
class AppConfig {
  /// Address of the SAT MART API, e.g. https://api.example.in
  static const apiUrl = String.fromEnvironment('API_URL');

  static const _storeId = String.fromEnvironment('STORE_ID');

  /// Set only by tests (package:sat_core/testing.dart), which have no build
  /// settings.
  static String? storeIdForTest;

  /// The store this build of the app shops at.
  static String get storeId => storeIdForTest ?? _storeId;

  // Supabase is used for sign-in only (phone and one-time code). All data
  // comes from the API.
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const storeName =
      String.fromEnvironment('STORE_NAME', defaultValue: 'SAT MART');

  static bool get isConfigured =>
      apiUrl.isNotEmpty &&
      storeId.isNotEmpty &&
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty;

  static Future<void> init() async {
    if (!isConfigured) {
      throw StateError(
        'The app is not configured. Run with '
        '--dart-define-from-file=config/env.json '
        '(API_URL, STORE_ID, SUPABASE_URL, SUPABASE_ANON_KEY).',
      );
    }
    // Accepts the new `sb_publishable_...` key (or a legacy anon key).
    final key = sessionKeyFor(supabaseUrl);
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        // The browser has no Keychain; there the default storage stays.
        localStorage: kIsWeb
            ? null
            : SecureSessionStorage(
                key: key,
                previous: SharedPreferencesLocalStorage(persistSessionKey: key),
              ),
      ),
    );
    installApi(buildDio(baseUrl: apiUrl, token: currentAccessToken));
  }
}

SupabaseClient get supa => Supabase.instance.client;

/// The signed-in person's token for the API, renewed first if it has run out.
Future<String?> currentAccessToken() async {
  final session = supa.auth.currentSession;
  if (session == null) return null;
  if (!session.isExpired) return session.accessToken;
  final renewed = await supa.auth.refreshSession();
  return renewed.session?.accessToken;
}

const offlineMessage =
    'No internet connection. Check your mobile data or Wi-Fi.';

/// True for "can't reach the server" failures (no network, DNS, timeouts),
/// as opposed to the server answering with an error. Checked by text so it
/// also works on web, where dart:io exceptions don't exist.
bool isNetworkError(Object e) {
  if (e is TimeoutException) return true;
  if (e is DioException) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.unknown:
        return e.response == null &&
            e.error != null &&
            isNetworkError(e.error!);
      default:
        return false;
    }
  }
  final s = e.toString();
  return s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('Connection refused') ||
      s.contains('Connection reset') ||
      s.contains('Connection closed') ||
      s.contains('Network is unreachable') ||
      s.contains('XMLHttpRequest error') || // web
      s.contains('Failed to fetch') || // web
      (e is AuthRetryableFetchException);
}

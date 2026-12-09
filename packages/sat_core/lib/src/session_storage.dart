import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'errors.dart';

/// Keeps the sign-in session (with its refresh token) in the iOS Keychain or
/// Android Keystore-backed storage, readable only on this device, instead of
/// plain app settings that backups copy to other phones.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({
    required this.key,
    FlutterSecureStorage? storage,
    LocalStorage? previous,
  })  : _storage = storage ?? defaultStorage,
        _previous = previous;

  final String key;
  final FlutterSecureStorage _storage;

  /// Where earlier app versions kept the session: moved over once, so an
  /// update does not sign anyone out.
  final LocalStorage? _previous;

  static const defaultStorage = FlutterSecureStorage(
    // Never to another phone, by backup or otherwise.
    iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
    mOptions: MacOsOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  /// Set in app settings once this app has started on this phone. The
  /// Keychain outlives uninstalling the app on iOS; app settings do not.
  @visibleForTesting
  static const installedFlag = 'secure_session_installed';

  @override
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final previous = _previous;
      String? old;
      if (previous != null) {
        await previous.initialize();
        if (await previous.hasAccessToken()) old = await previous.accessToken();
      }
      if (old != null) {
        if (!await _storage.containsKey(key: key)) {
          await _storage.write(key: key, value: old);
        }
        await previous!.removePersistedSession();
      } else if (prefs.getBool(installedFlag) != true) {
        // A fresh install (or a reinstall): a session left in the Keychain
        // by an earlier install must not sign someone in.
        await _storage.delete(key: key);
      }
      await prefs.setBool(installedFlag, true);
    } catch (e, st) {
      // Unreadable secure storage (rare, after a device restore): start
      // signed out rather than not at all.
      logError(e, st, 'session storage');
      await _forget();
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    try {
      return await _storage.containsKey(key: key);
    } catch (e, st) {
      logError(e, st, 'session storage');
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await _storage.read(key: key);
    } catch (e, st) {
      logError(e, st, 'session storage');
      await _forget();
      return null;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: key, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _forget();

  Future<void> _forget() async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Nothing more can be done; the session will not be read back anyway.
    }
  }
}

/// The storage key supabase_flutter uses by default for [supabaseUrl].
String sessionKeyFor(String supabaseUrl) =>
    'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token';

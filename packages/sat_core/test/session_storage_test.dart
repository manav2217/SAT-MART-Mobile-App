import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show SharedPreferencesLocalStorage;

void main() {
  const key = 'sb-abcd-auth-token';
  const secure = FlutterSecureStorage();

  SecureSessionStorage store() => SecureSessionStorage(
        key: key,
        storage: secure,
        previous: SharedPreferencesLocalStorage(persistSessionKey: key),
      );

  setUp(() => errorLogSink = (_) {});
  tearDown(() => errorLogSink = null);

  test('the key matches the one supabase_flutter uses', () {
    expect(sessionKeyFor('https://abcd.supabase.co'), key);
  });

  test('an update moves the saved session over: nobody is signed out',
      () async {
    SharedPreferences.setMockInitialValues({key: '{"session":1}'});
    FlutterSecureStorage.setMockInitialValues({});

    final s = store();
    await s.initialize();

    expect(await s.accessToken(), '{"session":1}');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(key), isFalse, reason: 'no plain copy is left');
  });

  test('a fresh install ignores a session an old install left behind',
      () async {
    // iOS keeps Keychain entries after the app is deleted.
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({key: '{"old":1}'});

    final s = store();
    await s.initialize();

    expect(await s.hasAccessToken(), isFalse);
  });

  test('after the first start, the session is kept between launches', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store().initialize();
    await store().persistSession('{"session":2}');

    final next = store();
    await next.initialize();

    expect(await next.accessToken(), '{"session":2}');
    await next.removePersistedSession();
    expect(await next.hasAccessToken(), isFalse);
  });
}

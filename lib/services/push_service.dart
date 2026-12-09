import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:sat_core/sat_core.dart';
import 'package:sat_core/api.dart' as gen;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import '../screens/order_detail_screen.dart';

/// Order-status push notifications (Firebase Cloud Messaging).
///
/// If Firebase isn't configured yet (no google-services.json) everything here
/// quietly does nothing, so the app keeps working without notifications.
class PushService {
  PushService._();

  static final navigatorKey = GlobalKey<NavigatorState>();
  static final _local = FlutterLocalNotificationsPlugin();
  static const _channel = AndroidNotificationChannel(
    'orders', // must match channel_id sent by the notify edge function
    'Order updates',
    description: 'Status of your SAT MART orders',
    importance: Importance.high,
  );

  static bool _ready = false;
  static String? _token;
  static bool _registered = false;
  // Set while _enableForUser() waits for the id from register().
  static Completer<String>? _pending;
  // ignore: unused_field
  static AppLifecycleListener? _lifecycle;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
    } catch (e) {
      logError(e, null, 'push init (Firebase not configured)');
      return;
    }
    _ready = true;

    FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _openFromPayload(r.payload),
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    // App open: FCM doesn't show a banner by itself, so show one locally.
    FirebaseMessaging.onMessage.listen(_showForeground);
    // App in background and user taps the notification.
    FirebaseMessaging.onMessageOpenedApp
        .listen((m) => _openOrder(m.data['order_id']));
    // App was closed and launched by tapping the notification.
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _openOrder(initial.data['order_id']));
    }

    // FCM sends this phone's id (Firebase Installation ID) after register(),
    // and again whenever it changes.
    FirebaseMessaging.instance.onRegistered.listen((id) {
      final pending = _pending;
      if (pending != null && !pending.isCompleted) {
        _pending = null;
        pending.complete(id);
        return;
      }
      if (id != _token && supa.auth.currentUser != null) {
        unawaited(_register(id)
            .catchError((Object e) => logError(e, null, 'push re-register')));
      }
    });
    supa.auth.onAuthStateChange.listen((s) {
      // tokenRefreshed = the session came back after being offline: retry then too.
      if (s.event == AuthChangeEvent.signedIn ||
          s.event == AuthChangeEvent.initialSession ||
          (s.event == AuthChangeEvent.tokenRefreshed && !_registered)) {
        if (s.session != null) unawaited(_enableForUser());
      }
    });
    // If registration failed (e.g. no internet), try again whenever the app is reopened.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (!_registered && supa.auth.currentSession != null) {
        unawaited(_enableForUser());
      }
    });
  }

  /// Ask permission (Android 13+/iOS) and register this phone for the signed-in user.
  static Future<void> _enableForUser() async {
    if (!_ready) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final pending = _pending = Completer<String>();
      await FirebaseMessaging.instance.register();
      await _register(
          await pending.future.timeout(const Duration(seconds: 20)));
    } catch (e) {
      logError(e, null, 'push registration');
    }
  }

  static Future<void> _register(String token) async {
    if (supa.auth.currentUser == null) return;
    _token = token;
    _registered = true;
    await api.notifications.registerDevice(
      body: gen.DeviceIn(
        token: token,
        app: gen.DeviceApp.customer,
        platform: defaultTargetPlatform.name,
      ),
    );
  }

  /// Call before signing out so this phone stops getting the old account's updates.
  ///
  /// Tells the API first. That can fail (offline), and after signing out no
  /// one can ask again for this account, so the phone's id is also dropped at
  /// Firebase: pushes to it fail from then on and the API forgets it. Signing
  /// in again registers a fresh id.
  static Future<void> unregister() async {
    if (!_ready) return;
    final t = _token;
    if (t != null && supa.auth.currentUser != null) {
      try {
        await api.notifications.unregisterDevice(body: gen.DeviceOut(token: t));
      } catch (e) {
        logError(e, null, 'push unregister');
      }
    }
    _token = null;
    _registered = false;
    try {
      await FirebaseMessaging.instance.unregister();
    } catch (e) {
      logError(e, null, 'push unregister (Firebase)');
    }
  }

  static Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    await _local.show(
      id: m.hashCode,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_notification',
          color: const Color(0xFF0F766E),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: jsonEncode(m.data),
    );
  }

  static void _openFromPayload(String? payload) {
    if (payload == null) return;
    try {
      _openOrder((jsonDecode(payload) as Map)['order_id'] as String?);
    } catch (e) {
      logError(e, null, 'push_service');
    }
  }

  static void _openOrder(String? orderId) {
    if (orderId == null) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: orderId)),
    );
  }
}

/// Runs in a separate isolate when a message arrives while the app is closed.
/// The system already shows notification messages, so nothing else to do here.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {}

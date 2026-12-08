import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sat_core/sat_core.dart';

/// Store-wide data: settings and categories, plus a [catalogVersion] counter
/// that goes up when the app comes back to the front or back online. Screens
/// that show items watch [catalogVersion] and reload.
class StoreState extends ChangeNotifier {
  StoreSettings settings = const StoreSettings();
  List<ProductCategory> categories = [];
  List<PromoBanner> banners = [];
  bool loading = true;
  String? error;
  int catalogVersion = 0;

  /// True while the server can't be reached. The app keeps retrying in the
  /// background and reloads everything by itself once the connection is back.
  bool offline = false;

  AppLifecycleListener? _lifecycle;
  Timer? _refresh;
  Timer? _retry;
  int _retrySeconds = 2;
  bool _reloading = false;

  /// How often an open app asks whether the store changed anything (opened or
  /// closed, new fee, new banner). Item lists reload when the app comes back
  /// to the front and on pull-to-refresh, not on this timer: reloading a list
  /// under someone who is scrolling it would lose their place.
  static const refreshEvery = Duration(minutes: 2);

  StoreState() {
    // Catch up on anything that changed while the app was in the background.
    _lifecycle = AppLifecycleListener(onResume: _catalogChanged);
    _refresh = Timer.periodic(refreshEvery, (_) {
      if (!offline) load(silent: true);
    });
  }

  Future<void> _catalogChanged() async {
    if (_reloading) return;
    _reloading = true;
    try {
      await load(silent: true);
      catalogVersion++;
      notifyListeners();
    } finally {
      _reloading = false;
    }
  }

  Future<void> load({bool silent = false}) async {
    _retry?.cancel();
    if (!silent) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final results =
          await Future.wait([CatalogApi.settings(), CatalogApi.categories()]);
      settings = results[0] as StoreSettings;
      categories = results[1] as List<ProductCategory>;
      // Banners are optional: a problem loading them never blocks the store.
      try {
        banners = await CatalogApi.banners();
      } catch (e, st) {
        logError(e, st, 'banners');
      }
      error = null;
      _retrySeconds = 2;
      if (offline) {
        // Back online: tell item screens to reload too.
        offline = false;
        catalogVersion++;
      }
    } catch (e) {
      if (isNetworkError(e)) {
        offline = true;
        error = offlineMessage;
        _scheduleRetry();
      } else if (!silent) {
        error = friendlyError(e);
      }
    }
    loading = false;
    notifyListeners();
  }

  /// Retry after 2, 4, 8, 16, then every 30 seconds until the server answers.
  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _retrySeconds), () => load(silent: true));
    _retrySeconds = (_retrySeconds * 2).clamp(2, 30);
  }

  /// "Try again" button: retry right away.
  Future<void> retryNow() {
    _retrySeconds = 2;
    return load(silent: true);
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _retry?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sat_core/sat_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CartLine {
  final Item item;
  int qty;
  CartLine(this.item, this.qty);
  int get totalPaise => item.pricePaise * qty;
}

/// Where the cart is kept between app launches (a phone setting store in the
/// app; an in-memory fake in tests).
abstract class CartStorage {
  Future<String?> read();
  Future<void> write(String? data);
}

class PrefsCartStorage implements CartStorage {
  static const _key = 'cart_v1';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> write(String? data) async {
    final prefs = await SharedPreferences.getInstance();
    if (data == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, data);
    }
  }
}

class Cart extends ChangeNotifier {
  Cart({CartStorage? storage}) : _storage = storage;

  final CartStorage? _storage;
  final Map<String, CartLine> _lines = {};

  List<CartLine> get lines => _lines.values.toList();
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.values.fold(0, (s, l) => s + l.qty);
  int get subtotalPaise => _lines.values.fold(0, (s, l) => s + l.totalPaise);
  int get savingsPaise => _lines.values.fold(
      0,
      (s, l) =>
          s +
          (l.item.mrpPaise > l.item.pricePaise
              ? (l.item.mrpPaise - l.item.pricePaise) * l.qty
              : 0));

  int qtyOf(String itemId) => _lines[itemId]?.qty ?? 0;

  /// Returns false if the stock limit was hit.
  bool add(Item item) {
    final line = _lines[item.id];
    final current = line?.qty ?? 0;
    if (current + 1 > item.stock) return false;
    if (line == null) {
      _lines[item.id] = CartLine(item, 1);
    } else {
      line.qty++;
    }
    _changed();
    return true;
  }

  void remove(Item item) {
    final line = _lines[item.id];
    if (line == null) return;
    line.qty--;
    if (line.qty <= 0) _lines.remove(item.id);
    _changed();
  }

  void clear() {
    _lines.clear();
    _changed();
  }

  List<Map<String, dynamic>> toOrderPayload() =>
      _lines.values.map((l) => {'item_id': l.item.id, 'qty': l.qty}).toList();

  /// Loads the cart saved on the phone, then refreshes it from the server:
  /// prices and stock are updated, items no longer sold are dropped, and
  /// quantities above the current stock are reduced.
  ///
  /// [fetch] returns the current rows for the given item ids (inactive and
  /// discontinued items left out). If it fails (offline), the saved cart is
  /// kept as it was and refreshed at checkout by the server anyway.
  Future<void> restore(
      {Future<List<Item>> Function(List<String> ids)? fetch}) async {
    final storage = _storage;
    if (storage == null) return;
    final String? raw;
    try {
      raw = await storage.read();
    } catch (e, st) {
      logError(e, st, 'cart restore');
      return;
    }
    if (raw == null || raw.isEmpty) return;

    final saved = <String, CartLine>{};
    try {
      for (final e in (jsonDecode(raw) as List)) {
        final m = Map<String, dynamic>.from(e as Map);
        final item = Item.fromJson(Map<String, dynamic>.from(m['item'] as Map));
        final qty = (m['qty'] as num).toInt();
        if (qty > 0) saved[item.id] = CartLine(item, qty);
      }
    } catch (e, st) {
      // Unreadable (e.g. from an older app version): start with an empty cart.
      logError(e, st, 'cart restore (bad saved data)');
      await storage.write(null);
      return;
    }
    if (saved.isEmpty) return;
    // Anything added while we were loading wins over the saved copy.
    for (final entry in saved.entries) {
      _lines.putIfAbsent(entry.key, () => entry.value);
    }
    notifyListeners();

    if (fetch == null) return;
    try {
      await refresh(fetch, only: saved.keys);
    } catch (_) {
      // Logged by refresh; the saved cart stays as it was.
    }
  }

  /// Brings prices and stock up to date from the server: items no longer sold
  /// are dropped and quantities above the stock are reduced. Throws when
  /// [fetch] fails (logged first), leaving the cart as it was.
  Future<void> refresh(Future<List<Item>> Function(List<String> ids) fetch,
      {Iterable<String>? only}) async {
    final ids = (only ?? _lines.keys).toList();
    if (ids.isEmpty) return;
    final List<Item> fresh;
    try {
      fresh = await fetch(ids);
    } catch (e, st) {
      logError(e, st, 'cart refresh');
      rethrow;
    }
    final byId = {for (final i in fresh) i.id: i};
    for (final id in ids) {
      final line = _lines[id];
      if (line == null) continue;
      final item = byId[id];
      final maxQty = item == null ? 0 : item.stock.floor();
      if (item == null || maxQty <= 0) {
        _lines.remove(id);
      } else {
        _lines[id] = CartLine(item, line.qty > maxQty ? maxQty : line.qty);
      }
    }
    _changed();
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  Future<void> _save() async {
    final storage = _storage;
    if (storage == null) return;
    try {
      await storage.write(_lines.isEmpty
          ? null
          : jsonEncode([
              for (final l in _lines.values)
                {'item': l.item.toJson(), 'qty': l.qty}
            ]));
    } catch (e, st) {
      logError(e, st, 'cart save');
    }
  }
}

import 'dart:convert';

import 'package:customer_app/cart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

class MemoryStorage implements CartStorage {
  String? data;
  int writes = 0;
  bool failRead = false;
  bool failWrite = false;
  MemoryStorage([this.data]);

  @override
  Future<String?> read() async {
    if (failRead) throw Exception('disk error');
    return data;
  }

  @override
  Future<void> write(String? d) async {
    if (failWrite) throw Exception('disk full');
    writes++;
    data = d;
  }
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  const atta = Item(
      id: 'a',
      name: 'Atta',
      pricePaise: 27900,
      mrpPaise: 30500,
      stock: 5,
      categoryName: 'Staples');
  const salt =
      Item(id: 's', name: 'Salt', pricePaise: 2700, mrpPaise: 2800, stock: 100);

  setUp(() => errorLogSink = (_) {});
  tearDown(() => errorLogSink = null);

  group('saving', () {
    test('every change is saved', () async {
      final store = MemoryStorage();
      final cart = Cart(storage: store)
        ..add(atta)
        ..add(atta)
        ..add(salt);
      await settle();
      final saved = jsonDecode(store.data!) as List;
      expect(saved, hasLength(2));
      expect(saved.firstWhere((e) => e['item']['id'] == 'a')['qty'], 2);
      cart.remove(salt);
      await settle();
      expect(jsonDecode(store.data!) as List, hasLength(1));
    });

    test('empty cart removes the saved copy', () async {
      final store = MemoryStorage();
      final cart = Cart(storage: store)..add(atta);
      await settle();
      cart.clear();
      await settle();
      expect(store.data, isNull);
    });

    test('a failing disk never breaks the cart', () async {
      final store = MemoryStorage()..failWrite = true;
      final cart = Cart(storage: store);
      expect(cart.add(atta), isTrue);
      await settle();
      expect(cart.count, 1);
    });

    test('no storage: works as before', () async {
      final cart = Cart()..add(atta);
      await cart.restore();
      expect(cart.count, 1);
    });
  });

  group('restoring', () {
    Future<String> savedCart(List<(Item, int)> lines) async {
      final store = MemoryStorage();
      final cart = Cart(storage: store);
      for (final (item, qty) in lines) {
        for (var i = 0; i < qty; i++) {
          cart.add(item);
        }
      }
      await settle();
      return store.data!;
    }

    test('comes back after a restart (offline, no refresh)', () async {
      final data = await savedCart([(atta, 3), (salt, 1)]);
      final cart = Cart(storage: MemoryStorage(data));
      await cart.restore();
      expect(cart.qtyOf('a'), 3);
      expect(cart.qtyOf('s'), 1);
      expect(cart.lines.firstWhere((l) => l.item.id == 'a').item.categoryName,
          'Staples');
      expect(cart.subtotalPaise, 27900 * 3 + 2700);
    });

    test('prices and stock are refreshed from the server', () async {
      final data = await savedCart([(atta, 2)]);
      final cart = Cart(storage: MemoryStorage(data));
      await cart.restore(fetch: (ids) async {
        expect(ids, ['a']);
        return [
          const Item(
              id: 'a',
              name: 'Atta',
              pricePaise: 29900,
              mrpPaise: 32000,
              stock: 9)
        ];
      });
      expect(cart.lines.single.item.pricePaise, 29900);
      expect(cart.subtotalPaise, 59800);
    });

    test('quantity is reduced to the current stock', () async {
      final data = await savedCart([(atta, 5)]);
      final cart = Cart(storage: MemoryStorage(data));
      await cart.restore(
          fetch: (_) async => [
                const Item(id: 'a', name: 'Atta', pricePaise: 27900, stock: 2.7)
              ]);
      expect(cart.qtyOf('a'), 2);
    });

    test('items no longer sold or out of stock are dropped', () async {
      final data = await savedCart([(atta, 1), (salt, 2)]);
      final store = MemoryStorage(data);
      final cart = Cart(storage: store);
      await cart.restore(
          fetch: (_) async =>
              [const Item(id: 's', name: 'Salt', pricePaise: 2700, stock: 0)]);
      expect(cart.isEmpty, isTrue);
      await settle();
      expect(store.data, isNull);
    });

    test('offline refresh keeps the saved cart', () async {
      final data = await savedCart([(atta, 2)]);
      final cart = Cart(storage: MemoryStorage(data));
      await cart.restore(
          fetch: (_) async => throw Exception('Failed host lookup'));
      expect(cart.qtyOf('a'), 2);
    });

    test('nothing saved', () async {
      final cart = Cart(storage: MemoryStorage());
      await cart.restore(fetch: (_) async => fail('should not fetch'));
      expect(cart.isEmpty, isTrue);
    });

    test('corrupt saved data is discarded', () async {
      final store = MemoryStorage('{not json');
      final cart = Cart(storage: store);
      await cart.restore();
      expect(cart.isEmpty, isTrue);
      expect(store.data, isNull);
    });

    test('saved data in an unexpected shape is discarded', () async {
      final store = MemoryStorage(jsonEncode([
        {'qty': 2}
      ]));
      await Cart(storage: store).restore();
      expect(store.data, isNull);
    });

    test('zero or negative quantities are ignored', () async {
      final store = MemoryStorage(jsonEncode([
        {'item': atta.toJson(), 'qty': 0},
        {'item': salt.toJson(), 'qty': -1},
      ]));
      final cart = Cart(storage: store);
      await cart.restore();
      expect(cart.isEmpty, isTrue);
    });

    test('unreadable storage leaves an empty, working cart', () async {
      final cart = Cart(storage: MemoryStorage()..failRead = true);
      await cart.restore();
      expect(cart.isEmpty, isTrue);
      expect(cart.add(atta), isTrue);
    });

    test('items added while loading are kept', () async {
      final data = await savedCart([(atta, 3)]);
      final cart = Cart(storage: MemoryStorage(data))..add(atta);
      await cart.restore();
      expect(cart.qtyOf('a'), 1, reason: 'live cart wins over the saved copy');
    });
  });

  test('refresh after "prices changed" shows the new prices', () async {
    final cart = Cart()
      ..add(atta)
      ..add(atta);
    await cart.refresh((ids) async {
      expect(ids, ['a']);
      return [const Item(id: 'a', name: 'Atta', pricePaise: 29900, stock: 9)];
    });
    expect(cart.subtotalPaise, 59800);

    // Offline: the cart stays as it was and the caller is told.
    await expectLater(
        cart.refresh((_) async => throw Exception('offline')), throwsException);
    expect(cart.subtotalPaise, 59800);
  });
}

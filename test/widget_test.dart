import 'package:customer_app/cart.dart';
import 'package:customer_app/services/payment_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  const atta =
      Item(id: 'a', name: 'Atta', pricePaise: 27900, mrpPaise: 30500, stock: 2);
  const salt =
      Item(id: 's', name: 'Salt', pricePaise: 2700, mrpPaise: 2700, stock: 100);

  group('Cart', () {
    test('respects stock and totals', () {
      final cart = Cart();
      expect(cart.add(atta), isTrue);
      expect(cart.add(atta), isTrue);
      expect(cart.add(atta), isFalse, reason: 'only 2 in stock');
      expect(cart.count, 2);
      expect(cart.subtotalPaise, 55800);
      expect(cart.savingsPaise, 5200);
      cart.remove(atta);
      expect(cart.toOrderPayload(), [
        {'item_id': 'a', 'qty': 1}
      ]);
    });

    test('empty cart', () {
      final cart = Cart();
      expect(cart.isEmpty, isTrue);
      expect(cart.count, 0);
      expect(cart.subtotalPaise, 0);
      expect(cart.savingsPaise, 0);
      expect(cart.toOrderPayload(), isEmpty);
      expect(cart.qtyOf('a'), 0);
    });

    test('out-of-stock item cannot be added', () {
      final cart = Cart();
      expect(
          cart.add(const Item(id: 'x', name: 'x', pricePaise: 1000, stock: 0)),
          isFalse);
      expect(cart.isEmpty, isTrue);
    });

    test('fractional stock: 1.5 kg allows only 1 unit', () {
      final cart = Cart();
      const loose =
          Item(id: 'l', name: 'Loose dal', pricePaise: 12000, stock: 1.5);
      expect(cart.add(loose), isTrue);
      expect(cart.add(loose), isFalse);
    });

    test('removing an item not in the cart does nothing', () {
      final cart = Cart();
      var notified = 0;
      cart.addListener(() => notified++);
      cart.remove(atta);
      expect(notified, 0);
      expect(cart.isEmpty, isTrue);
    });

    test('removing the last unit removes the line', () {
      final cart = Cart()..add(atta);
      cart.remove(atta);
      expect(cart.isEmpty, isTrue);
      expect(cart.lines, isEmpty);
    });

    test('no savings when price equals or is above MRP', () {
      final cart = Cart()
        ..add(salt)
        ..add(const Item(
            id: 'p', name: 'p', pricePaise: 5000, mrpPaise: 4000, stock: 5));
      expect(cart.savingsPaise, 0);
      expect(cart.subtotalPaise, 7700);
    });

    test('multiple items', () {
      final cart = Cart()
        ..add(atta)
        ..add(salt)
        ..add(salt);
      expect(cart.count, 3);
      expect(cart.lines, hasLength(2));
      expect(cart.qtyOf('s'), 2);
      expect(cart.subtotalPaise, 27900 + 5400);
    });

    test('paise totals are exact', () {
      final cart = Cart();
      const biscuit =
          Item(id: 'b', name: 'b', pricePaise: 950, mrpPaise: 1000, stock: 10);
      for (var i = 0; i < 3; i++) {
        cart.add(biscuit);
      }
      expect(cart.subtotalPaise, 2850);
      expect(cart.savingsPaise, 150);
    });

    test('clear empties and notifies', () {
      final cart = Cart()..add(atta);
      var notified = 0;
      cart.addListener(() => notified++);
      cart.clear();
      expect(cart.isEmpty, isTrue);
      expect(notified, 1);
    });

    test('listeners are notified on add and remove', () {
      final cart = Cart();
      var notified = 0;
      cart.addListener(() => notified++);
      cart.add(atta);
      cart.remove(atta);
      expect(notified, 2);
    });

    test('failed add does not notify', () {
      final cart = Cart()
        ..add(atta)
        ..add(atta);
      var notified = 0;
      cart.addListener(() => notified++);
      cart.add(atta);
      expect(notified, 0);
    });
  });

  group('payment failure messages', () {
    test('cancelled by customer', () {
      expect(paymentFailureMessage(Razorpay.PAYMENT_CANCELLED),
          contains('cancelled'));
    });

    test('network error', () {
      expect(paymentFailureMessage(Razorpay.NETWORK_ERROR), offlineMessage);
    });

    test('anything else is friendly and never technical', () {
      for (final code in [
        Razorpay.INVALID_OPTIONS,
        Razorpay.TLS_ERROR,
        Razorpay.INCOMPATIBLE_PLUGIN,
        Razorpay.UNKNOWN_ERROR,
        null,
        999
      ]) {
        final m = paymentFailureMessage(code);
        expect(m, contains('not completed'), reason: '$code');
        expect(m, isNot(contains('{')));
      }
    });
  });
}

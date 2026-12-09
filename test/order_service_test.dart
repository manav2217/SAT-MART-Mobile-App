import 'package:customer_app/services/order_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';
import 'package:sat_core/testing.dart';

Map<String, Object?> orderJson({
  String id = 'o-1',
  String status = 'placed',
  String method = 'cod',
  int total = 5400,
}) =>
    {
      'id': id,
      'store_id': 'store-test',
      'order_no': 1001,
      'status': status,
      'fulfillment': 'pickup',
      'payment_method': method,
      'payment_status': 'pending',
      'subtotal_paise': total,
      'delivery_fee_paise': 0,
      'total_paise': total,
      'address': null,
      'customer_name': null,
      'customer_phone': null,
      'notes': null,
      'payment_expires_at': null,
      'created_at': '2026-12-09T06:30:00Z',
      'items': <Object>[],
    };

const checkoutJson = {
  'provider': 'razorpay',
  'key_id': 'rzp_test_key',
  'provider_order_id': 'order_abc',
  'amount_paise': 5400,
  'currency': 'INR',
  'prefill_contact': '+919876543210',
  'prefill_email': null,
};

const cart = [
  {'item_id': 'i-1', 'qty': 2}
];

void main() {
  setUp(() => errorLogSink = (_) {});
  tearDown(() {
    errorLogSink = null;
    resetApiForTest();
  });

  group('placing an order', () {
    test('sends what and how many, never a price', () async {
      final server = FakeServer((_) => Answer(201, orderJson()));
      useFakeServer(server);

      final placed = await OrderService.createOrder(
        orderKey: 'key-1',
        items: cart,
        fulfillment: 'pickup',
        paymentMethod: 'cod',
        expectedTotalPaise: 5400,
        notes: '  ',
      );

      expect(placed.id, 'o-1');
      expect(placed.orderNo, 1001);
      expect(placed.totalPaise, 5400);
      expect(placed.razorpay, isNull);
      final sent = server.requests.single;
      expect(
          '${sent.method} ${sent.path}', 'POST /v1/stores/store-test/orders');
      expect(sent.headers['idempotency-key'], 'key-1');
      expect(sent.body, {
        'items': [
          {'item_id': 'i-1', 'qty': 2}
        ],
        'fulfillment': 'pickup',
        'payment_method': 'cod',
        'expected_total_paise': 5400,
      });
    });

    test('a retry that finds the order already made is a success too',
        () async {
      // 201 for a new order, 200 for one the key already made.
      for (final status in [201, 200]) {
        useFakeServer(FakeServer((_) => Answer(status, orderJson())));
        final placed = await OrderService.createOrder(
            orderKey: 'key-1',
            items: cart,
            fulfillment: 'pickup',
            paymentMethod: 'cod',
            expectedTotalPaise: 5400);
        expect(placed.id, 'o-1', reason: 'status $status');
      }
    });

    test('online: starts the payment and hands Razorpay what it needs',
        () async {
      final server = FakeServer((r) => r.path.endsWith('/payment')
          ? const Answer(200, checkoutJson)
          : Answer(
              201, orderJson(method: 'online', status: 'pending_payment')));
      useFakeServer(server);

      final placed = await OrderService.createOrder(
          orderKey: 'key-1',
          items: cart,
          fulfillment: 'delivery',
          paymentMethod: 'online',
          expectedTotalPaise: 5400,
          addressId: 'a-1',
          notes: 'Ring the bell');

      expect(server.requests.map((r) => '${r.method} ${r.path}'), [
        'POST /v1/stores/store-test/orders',
        'POST /v1/orders/o-1/payment',
      ]);
      expect((server.requests.first.body as Map)['address_id'], 'a-1');
      expect((server.requests.first.body as Map)['notes'], 'Ring the bell');
      expect(placed.razorpay, {
        'key_id': 'rzp_test_key',
        'amount': 5400,
        'currency': 'INR',
        'order_id': 'order_abc',
        'prefill': {'contact': '+919876543210'},
      });
    });

    test('a payment the API refuses to start frees the order at once',
        () async {
      final server = FakeServer((r) {
        if (r.path.endsWith('/payment')) {
          return Answer.problem(409, 'payment.not_available',
              'Online payment is not available right now');
        }
        if (r.path.endsWith('/cancel')) {
          return Answer(200, orderJson(status: 'cancelled'));
        }
        return Answer(201, orderJson(method: 'online'));
      });
      useFakeServer(server);

      await expectLater(
          OrderService.createOrder(
              orderKey: 'key-1',
              items: cart,
              fulfillment: 'pickup',
              paymentMethod: 'online',
              expectedTotalPaise: 5400),
          throwsA(isA<DioException>()));

      expect(server.requests.last.path, '/v1/orders/o-1/cancel');
    });

    test('a lost connection while starting payment leaves the order to retry',
        () async {
      var dead = false;
      final server = FakeServer((r) {
        if (r.path.endsWith('/payment')) {
          if (dead) throw connectionLost();
          return const Answer(200, checkoutJson);
        }
        return Answer(201, orderJson(method: 'online'));
      });
      useFakeServer(server);
      Future<PlacedOrder> attempt() => OrderService.createOrder(
          orderKey: 'key-1',
          items: cart,
          fulfillment: 'pickup',
          paymentMethod: 'online',
          expectedTotalPaise: 5400);

      dead = true;
      final failed =
          await attempt().then<Object?>((_) => null, onError: (e) => e);
      expect(isNetworkError(failed!), isTrue);
      expect(server.requests.where((r) => r.path.endsWith('/cancel')), isEmpty);

      // Same key again: the API answers with the order it already made.
      dead = false;
      final placed = await attempt();
      expect(placed.razorpay!['order_id'], 'order_abc');
      final keys = server.requests
          .where((r) => r.path.endsWith('/orders'))
          .map((r) => r.headers['idempotency-key']);
      expect(keys, ['key-1', 'key-1']);
    });

    test('order keys are random and long enough', () {
      final keys = {for (var i = 0; i < 200; i++) OrderService.newOrderKey()};
      expect(keys, hasLength(200));
      expect(keys.every((k) => RegExp(r'^[0-9a-f]{32}$').hasMatch(k)), isTrue);
    });
  });

  group('the live order list', () {
    Order order(int no) => Order(
        id: 'o-$no',
        orderNo: no,
        userId: '',
        status: OrderStatus.placed,
        fulfillment: 'pickup',
        paymentMethod: 'cod',
        paymentStatus: 'pending',
        totalPaise: 100,
        createdAt: DateTime(2026));

    test('loads at once, then again on a timer while watched', () async {
      var calls = 0;
      final seen = <int>[];
      final sub = OrderService.myOrders(
              every: const Duration(milliseconds: 20),
              fetch: () async => [order(++calls)])
          .listen((o) => seen.add(o.single.orderNo));

      await Future<void>.delayed(const Duration(milliseconds: 70));
      await sub.cancel();
      final atCancel = calls;
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(seen.first, 1);
      expect(seen.length, greaterThanOrEqualTo(3));
      expect(calls, atCancel, reason: 'stops asking once nobody is watching');
    });

    test('a first load that fails is an error to show', () async {
      final stream = OrderService.myOrders(
          every: const Duration(seconds: 5),
          fetch: () async => throw Exception('down'));
      await expectLater(stream, emitsError(isA<Exception>()));
    });

    test('a refresh that fails keeps the list that is on screen', () async {
      var calls = 0;
      final events = <Object>[];
      final sub = OrderService.myOrders(
          every: const Duration(milliseconds: 15),
          fetch: () async {
            calls++;
            if (calls == 2) throw Exception('blip');
            return [order(calls)];
          }).listen((o) => events.add(o.single.orderNo), onError: events.add);

      await Future<void>.delayed(const Duration(milliseconds: 70));
      await sub.cancel();

      expect(events.take(2), [1, 3]);
      expect(events.whereType<Exception>(), isEmpty);
    });

    test('asks the API for this store\'s orders', () async {
      final server = FakeServer((_) => Answer(200, {
            'items': [
              {
                'id': 'o-9',
                'store_id': 'store-test',
                'order_no': 1009,
                'status': 'out_for_delivery',
                'fulfillment': 'delivery',
                'payment_method': 'online',
                'payment_status': 'paid',
                'total_paise': 12550,
                'created_at': '2026-12-09T06:30:00Z',
              }
            ],
            'next_cursor': null,
          }));
      useFakeServer(server);

      final orders = await OrderService.myOrders().first;

      expect(server.requests.single.uri.queryParameters,
          {'store_id': 'store-test', 'limit': '50'});
      final o = orders.single;
      expect(o.status, OrderStatus.outForDelivery);
      expect(o.totalPaise, 12550);
      expect(o.isPaid, isTrue);
      expect(o.lines, isEmpty, reason: 'the list has no lines; detail does');
    });
  });

  group('addresses', () {
    const home = Address(
        recipientName: 'Asha',
        phone: '9876543210',
        line1: '12 Station Road',
        city: 'Anand',
        pincode: '388001',
        isDefault: true);
    Map<String, Object?> saved(String id) => {
          'id': id,
          'label': 'Home',
          'recipient_name': 'Asha',
          'phone': '9876543210',
          'line1': '12 Station Road',
          'line2': null,
          'landmark': null,
          'city': 'Anand',
          'state': null,
          'pincode': '388001',
          'is_default': true,
        };

    test('a new address is created; one with an id is changed', () async {
      final server = FakeServer((r) => Answer(r.method == 'POST' ? 201 : 200,
          saved(r.method == 'POST' ? 'a-new' : 'a-7')));
      useFakeServer(server);

      final created = await OrderService.saveAddress(home);
      final changed = await OrderService.saveAddress(Address(
          id: 'a-7',
          recipientName: home.recipientName,
          phone: home.phone,
          line1: home.line1,
          city: home.city,
          pincode: home.pincode));

      expect(created.id, 'a-new');
      expect(changed.id, 'a-7');
      expect(server.requests.map((r) => '${r.method} ${r.path}'),
          ['POST /v1/me/addresses', 'PATCH /v1/me/addresses/a-7']);
      // One request each: the API moves "default" off the other addresses.
      expect(server.requests, hasLength(2));
    });
  });
}

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/api.dart' as gen;
import 'package:sat_core/sat_core.dart';
import 'package:sat_core/testing.dart';

Map<String, Object?> itemJson(String id, String name,
        {int price = 2700,
        int? mrp,
        bool inStock = true,
        String? low,
        String? category}) =>
    {
      'id': id,
      'name': name,
      'description': null,
      'category_id': category,
      'brand': null,
      'unit': '1 kg',
      'barcode': null,
      'mrp_paise': mrp ?? price,
      'price_paise': price,
      'in_stock': inStock,
      'low_stock_qty': low,
      'is_featured': false,
      'image_url': null,
    };

Future<Object> failure(Future<void> Function() call) async {
  try {
    await call();
  } catch (e) {
    return e;
  }
  fail('expected the call to fail');
}

void main() {
  setUp(() => errorLogSink = (_) {});
  tearDown(() {
    errorLogSink = null;
    resetApiForTest();
  });

  group('every request', () {
    test('carries the login token when signed in', () async {
      final server = FakeServer((_) => const Answer(200, <Object>[]));
      useFakeServer(server, token: 'abc');

      await api.addresses.listAddresses();

      expect(server.requests.single.headers['Authorization'], 'Bearer abc');
      expect(server.requests.single.uri.toString(),
          'https://api.test/v1/me/addresses');
    });

    test('carries none when signed out, so public calls still work', () async {
      final server = FakeServer((_) => const Answer(200, <Object>[]));
      useFakeServer(server, token: null);

      await CatalogApi.categories();

      expect(
          server.requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('still goes out when the login could not be renewed', () async {
      final server = FakeServer((_) => const Answer(200, <Object>[]));
      installApi(buildDio(
        baseUrl: 'https://api.test',
        token: () async => throw Exception('offline'),
        adapter: server,
      ));

      await CatalogApi.categories();

      expect(server.requests, hasLength(1));
    });
  });

  group('what the customer is told when a call fails', () {
    Future<String> messageFor(Answer answer) async {
      useFakeServer(FakeServer((_) => answer));
      return userMessageFor(await failure(() => api.identity.readMe()));
    }

    test('the API\'s own words for something the customer can act on',
        () async {
      expect(
          await messageFor(Answer.problem(
              409, 'order.out_of_stock', 'Tata Salt is out of stock')),
          'Tata Salt is out of stock');
      expect(
          await messageFor(Answer.problem(
              409, 'order.store_closed', 'The store is closed',
              detail: 'Please try again later.')),
          'The store is closed. Please try again later.');
    });

    test('fixed wording for sign-in, permission and rate limits', () async {
      expect(await messageFor(Answer.problem(401, 'auth.invalid_token', 'x')),
          sessionExpiredMessage);
      expect(await messageFor(Answer.problem(403, 'auth.forbidden', 'x')),
          permissionMessage);
      expect(await messageFor(Answer.problem(429, 'rate.limited', 'x')),
          tooManyAttemptsMessage);
    });

    test('nothing about the server\'s insides', () async {
      expect(
          await messageFor(Answer.problem(500, 'server.error',
              'Traceback: relation "orders" does not exist')),
          serverErrorMessage);
      // A gateway's own error page, not from the API at all.
      expect(await messageFor(const Answer(502, 'Bad gateway')),
          serverErrorMessage);
      expect(await messageFor(const Answer(404, '<html>Not here</html>')),
          genericErrorMessage);
    });

    test('a malformed request is our bug, not their typing', () async {
      expect(
          await messageFor(Answer.problem(
              422, 'request.invalid', 'The request is not valid',
              detail: 'Check the fields.')),
          invalidDetailsMessage);
    });

    test('"no internet" when there was no answer at all', () async {
      useFakeServer(FakeServer((_) => throw const FormatException('unused')));
      final server = FakeServer((_) => const Answer(200));
      final dio = buildDio(
          baseUrl: 'https://api.test', token: () async => null, adapter: server)
        ..interceptors.add(InterceptorsWrapper(
            onRequest: (o, h) => h.reject(noConnection(o))));
      installApi(dio);

      final e = await failure(() => api.identity.readMe());

      expect(isNetworkError(e), isTrue);
      expect(userMessageFor(e), offlineMessage);
      expect(server.requests, isEmpty);
    });

    test('timeouts count as no internet; a refusal does not', () {
      final o = RequestOptions(path: '/x');
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
      ]) {
        expect(
            isNetworkError(DioException(requestOptions: o, type: type)), isTrue,
            reason: type.name);
      }
      expect(
          isNetworkError(DioException(
              requestOptions: o,
              type: DioExceptionType.badResponse,
              response: Response(requestOptions: o, statusCode: 409))),
          isFalse);
    });

    test('the code and extra details are kept for the app to act on', () async {
      useFakeServer(FakeServer((_) => Answer.problem(
          409, 'order.insufficient_stock', 'Only 2 left',
          extra: {'item_id': 'i-1', 'available': '2'})));

      final e = await failure(() => api.identity.readMe()) as DioException;
      final problem = ApiException.from(e)!;

      expect(problem.code, 'order.insufficient_stock');
      expect(problem.status, 409);
      expect(problem.requestId, 'req-test');
      expect(problem.extra, {'item_id': 'i-1', 'available': '2'});
    });
  });

  group('catalogue', () {
    test('an item list asks for the right page, in the right order', () async {
      final server = FakeServer((_) => Answer(200, {
            'items': [itemJson('i-1', 'Atta')],
            'next_cursor': 'c2',
          }));
      useFakeServer(server);

      final page = await CatalogApi.itemsPage(
          categoryId: 'cat-1',
          search: '  atta ',
          sort: ItemSort.priceHigh,
          cursor: 'c1',
          limit: 20);

      expect(page.items.single.name, 'Atta');
      expect(page.next, 'c2');
      final sent = server.requests.single.uri;
      expect(sent.path, '/v1/shop/items');
      expect(sent.queryParameters, {
        'category_id': 'cat-1',
        'q': 'atta',
        'sort': 'price_desc',
        'cursor': 'c1',
        'limit': '20',
      });
    });

    test('filters that are off are left out, not sent as false', () async {
      final server = FakeServer(
          (_) => const Answer(200, {'items': <Object>[], 'next_cursor': null}));
      useFakeServer(server);

      final page = await CatalogApi.itemsPage(search: '  ');

      expect(page.next, isNull);
      expect(server.requests.single.uri.queryParameters,
          {'sort': 'name', 'limit': '40'});
    });

    test('a saved cart of any size is fetched 100 ids at a time', () async {
      final server = FakeServer((r) => Answer(200, {
            'items': [
              for (final id in r.uri.queryParametersAll['ids']!)
                itemJson(id, 'Item $id')
            ],
            'next_cursor': null,
          }));
      useFakeServer(server);
      final ids = [for (var i = 0; i < 230; i++) 'i-$i'];

      final items = await CatalogApi.itemsByIds(ids);

      expect(items.map((i) => i.id), ids);
      expect(
          server.requests
              .map((r) => r.uri.queryParametersAll['ids']!.length)
              .toList(),
          [100, 100, 30]);
      expect(await CatalogApi.itemsByIds([]), isEmpty);
      expect(server.requests, hasLength(3), reason: 'nothing asked for none');
    });

    test('items carry their category\'s name once categories are loaded',
        () async {
      useFakeServer(FakeServer((r) => r.path.endsWith('/categories')
          ? const Answer(200, [
              {
                'id': 'c-1',
                'name': 'Kirana',
                'image_url': null,
                'sort_order': 0
              }
            ])
          : Answer(200, {
              'items': [
                itemJson('i-1', 'Atta', category: 'c-1'),
                itemJson('i-2', 'Loose', category: null),
              ],
              'next_cursor': null,
            })));

      await CatalogApi.categories();
      final items = await CatalogApi.items();

      expect(items.map((i) => i.categoryName), ['Kirana', null]);
    });

    test('the count for a list header uses the list\'s filters', () async {
      final server = FakeServer((_) => const Answer(200, {'count': 128}));
      useFakeServer(server);

      expect(await CatalogApi.countItems(featuredOnly: true), 128);
      expect(server.requests.single.uri.path, endsWith('/items/count'));
      expect(server.requests.single.uri.queryParameters, {'featured': 'true'});
    });
  });

  group('what the API sends, as the screens see it', () {
    Item item(Map<String, Object?> json) =>
        itemFromApi(gen.ItemOut.fromJson(json));

    test('prices stay in paise, exactly as the API sends them', () {
      final i = item(itemJson('i', 'Ghee', price: 61950, mrp: 65000));
      expect(i.pricePaise, 61950);
      expect(i.mrpPaise, 65000);
      expect(rupees(i.pricePaise), '₹619.50');
      expect(i.discountPercent, 5);
    });

    test('stock: the number when few are left, "plenty" otherwise', () {
      expect(item(itemJson('i', 'x', low: '3.000')).stock, 3);
      expect(item(itemJson('i', 'x')).stock, plentyInStock);
      expect(item(itemJson('i', 'x')).inStock, isTrue);
      final gone = item(itemJson('i', 'x', inStock: false));
      expect(gone.stock, 0);
      expect(gone.inStock, isFalse);
    });

    Map<String, Object?> orderJson(String status) => {
          'id': 'o-1',
          'order_no': 1042,
          'status': status,
          'fulfillment': 'delivery',
          'payment_method': 'cod',
          'payment_status': 'pending',
          'subtotal_paise': 5400,
          'delivery_fee_paise': 2000,
          'total_paise': 7400,
          'address': {
            'recipient_name': 'Asha Patel',
            'phone': '9876543210',
            'line1': '12 Station Road',
            'city': 'Anand',
            'pincode': '388001',
          },
          'customer_name': 'Asha Patel',
          'customer_phone': '+919876543210',
          'notes': null,
          'payment_expires_at': null,
          'scheduled_for': null,
          'created_at': '2026-12-09T06:30:00Z',
          'items': [
            {
              'item_id': 'i-1',
              'name': 'Tata Salt',
              'unit': '1 kg',
              'qty': '2.000',
              'price_paise': 2700,
              'mrp_paise': 2800,
              'line_total_paise': 5400,
            }
          ],
        };

    test('an order with its lines, address and totals', () {
      final o = orderFromApi(gen.OrderOut.fromJson(orderJson('packed')));

      expect(o.displayNo, '#1042');
      expect(o.status, OrderStatus.packed);
      expect([o.subtotalPaise, o.deliveryFeePaise, o.totalPaise],
          [5400, 2000, 7400]);
      expect(o.isDelivery, isTrue);
      expect(o.paymentLabel, 'Cash/UPI on delivery');
      expect(o.address!.oneLine, '12 Station Road, Anand - 388001');
      expect(o.createdAt.toUtc(), DateTime.utc(2026, 12, 9, 6, 30));
      final line = o.lines.single;
      expect([line.name, line.qty, line.pricePaise, line.lineTotalPaise],
          ['Tata Salt', 2, 2700, 5400]);
    });

    test('a row of the order list does not make up a subtotal or fee', () {
      final o = orderFromSummary(gen.OrderSummary.fromJson({
        'id': 'o-1',
        'order_no': 1042,
        'status': 'placed',
        'fulfillment': 'delivery',
        'payment_method': 'cod',
        'payment_status': 'pending',
        'total_paise': 7400,
        'created_at': '2026-12-09T06:30:00Z',
        'scheduled_for': null,
      }));
      expect(o.totalPaise, 7400);
      expect(o.subtotalPaise, isNull);
      expect(o.deliveryFeePaise, isNull);
    });

    test('a status from a newer API does not crash an older app', () {
      final o = orderFromApi(gen.OrderOut.fromJson(orderJson('at_the_door')));
      expect(o.status, OrderStatus.placed);
    });

    test('shop rules', () {
      final s = settingsFromApi(gen.Storefront.fromJson({
        'name': 'Test Mart',
        'rules': {
          'phone': '02692 123456',
          'address': null,
          'is_open': false,
          'opens_at': '10:00:00',
          'closes_at': '22:00:00',
          'delivery_enabled': true,
          'pickup_enabled': false,
          'cod_enabled': true,
          'online_payment_enabled': false,
          'delivery_fee_paise': 2500,
          'free_delivery_above_paise': 50000,
          'min_order_paise': 10000,
          'delivery_pincodes': ['388001'],
          'payment_window_minutes': 15,
        },
        'open_now': false,
        'next_opening_at': null,
      }));

      expect(s.storeName, 'Test Mart');
      expect(s.isOpen, isFalse);
      expect(s.pickupEnabled, isFalse);
      expect(s.deliveryFeeFor(49999), 2500);
      expect(s.deliveryFeeFor(50000), 0);
      expect(s.minOrderPaise, 10000);
      expect(s.deliveryPincodes, ['388001']);
      expect(s.opensLater(), isNull);
    });

    test('a shop outside its hours says when it opens', () {
      final now = DateTime.utc(2026, 12, 21, 17);
      final opening = DateTime.utc(2026, 12, 22, 4, 30);
      final s = StoreSettings(nextOpeningAt: opening);

      expect(s.opensLater(now: now), opening);
      expect(s.opensLater(now: opening), isNull, reason: 'it has opened since');
      expect(
          StoreSettings(isOpen: false, nextOpeningAt: opening)
              .opensLater(now: now),
          isNull);
    });

    test('clearing an optional address line is sent, not skipped', () {
      const a = Address(
          id: 'a-1',
          recipientName: 'Asha',
          phone: '9876543210',
          line1: '12 Station Road',
          city: 'Anand',
          pincode: '388001');

      final sent = addressToPatch(a).toJson();

      expect(sent['line2'], '');
      expect(sent['landmark'], '');
      expect(sent['state'], '');
      // A new address simply leaves them out.
      expect(addressToCreate(a).toJson()['line2'], isNull);
    });
  });

  group('error reports', () {
    tearDown(ErrorReporter.resetForTest);

    test('go to the API, with personal details removed', () async {
      final server = FakeServer((_) => const Answer(204));
      useFakeServer(server);
      ErrorReporter.install(app: 'customer', version: '1.2.3');

      logError(Exception('failed for asha@example.in'), null, 'checkout');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final sent = server.requests.single;
      expect(sent.path, '/v1/app-errors');
      final body = sent.body as Map;
      expect(body['app'], 'customer');
      expect(body['location'], 'checkout');
      expect(body['app_version'], '1.2.3');
      expect(body['message'], contains('<email>'));
      expect(body['message'], isNot(contains('asha')));
    });

    test('a report that cannot be sent is dropped quietly', () async {
      useFakeServer(
          FakeServer((_) => Answer.problem(500, 'server.error', 'down')));
      ErrorReporter.install(app: 'customer');

      logError(Exception('boom'), null, 'x');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // Reaching here without an unhandled error is the test.
    });
  });
}

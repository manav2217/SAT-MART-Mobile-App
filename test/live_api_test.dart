// The app's data layer against the real API, not a fake.
//
// Skipped unless LIVE_API_URL is set. To run it:
//   1. in the backend repo:  docker compose up -d --build
//   2. here:  LIVE_API_URL=http://localhost:8000 flutter test test/live_api_test.dart
//
// It empties the local database's shop and sets it up again as "Live Mart",
// so it can be run again and again. Never point it at a real server.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:customer_app/cart.dart';
import 'package:customer_app/services/order_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

final _url = Platform.environment['LIVE_API_URL'];
final _backend = Platform.environment['BACKEND_DIR'] ?? '../backend';

/// Everything the shop holds. Only ever run against the local Docker database.
const _resetSql = '''
TRUNCATE app.order_events, app.order_items, app.payments, app.orders, app.order_counters,
  app.staff_notices, app.outbox_events, app.device_tokens, app.app_errors,
  app.sync_runs, app.agent_keys, app.banners, app.items, app.categories,
  app.invitations, app.memberships, app.addresses, app.users;
DELETE FROM app.shop_settings;
INSERT INTO app.shop_settings (id) VALUES (1);
''';
// The local API's signing secret (backend/docker-compose.yml). Not a secret.
final _secret = Platform.environment['LOCAL_JWT_SECRET'] ??
    'local-development-secret-not-used-anywhere-else';

String _token(String subject) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final body = '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({
        'sub': subject,
        'aud': 'authenticated',
        'iat': now,
        'exp': now + 3600,
        'phone': '919876543210',
      })}';
  final mac = Hmac(sha256, utf8.encode(_secret)).convert(utf8.encode(body));
  return '$body.${base64Url.encode(mac.bytes).replaceAll('=', '')}';
}

void main() {
  if (_url == null) {
    test('live API tests', () {}, skip: 'set LIVE_API_URL to run');
    return;
  }

  final tag = Random().nextInt(1 << 32).toRadixString(16);
  final owner = 'owner-live-$tag';
  final customer = 'customer-live-$tag';
  late Dio staff; // the owner, for setting the shop up
  String? signedInAs;
  final ids = <String, String>{};

  setUpAll(() async {
    // There is one shop: empty the local one, then set it up again.
    Future<void> compose(List<String> args) async {
      final done = await Process.run(
          'docker', ['compose', 'exec', '-T', ...args],
          workingDirectory: _backend);
      if (done.exitCode != 0) throw StateError('${done.stderr}');
    }

    await compose([
      'db', 'psql', '-U', 'satmart', '-d', 'satmart', //
      '-v', 'ON_ERROR_STOP=1', '-c', _resetSql
    ]);
    await compose([
      'api', 'python', '-m', 'app.cli', 'setup-shop', //
      '--name', 'Live Mart', '--owner-subject', owner
    ]);

    staff = Dio(BaseOptions(
        baseUrl: '$_url/v1/admin',
        headers: {'Authorization': 'Bearer ${_token(owner)}'}));
    final kirana =
        await staff.post<Map>('/categories', data: {'name': 'Kirana'});
    ids['Kirana'] = kirana.data!['id'] as String;
    for (final (name, price, stock) in [
      ('Tata Salt', 2700, '100'),
      ('Amul Ghee', 61950, '3'),
      ('Besan', 9000, '40'),
      ('Old Stock', 500, '0'),
    ]) {
      final item = await staff.post<Map>('/items', data: {
        'name': name,
        'price_paise': price,
        'stock': stock,
        'category_id': ids['Kirana'],
      });
      ids[name] = item.data!['id'] as String;
    }

    installApi(buildDio(
        baseUrl: _url!,
        token: () async => signedInAs == null ? null : _token(signedInAs!)));
    errorLogSink = (_) {};
  });

  test('browsing needs no login', () async {
    final settings = await CatalogApi.settings();
    final categories = await CatalogApi.categories();
    final byName = await CatalogApi.itemsPage(limit: 3);
    final rest = await CatalogApi.itemsPage(limit: 3, cursor: byName.next);
    final dearest = await CatalogApi.items(sort: ItemSort.priceHigh);

    expect(settings.storeName, 'Live Mart');
    expect(categories.single.name, 'Kirana');
    expect(
        byName.items.map((i) => i.name), ['Amul Ghee', 'Besan', 'Old Stock']);
    expect(rest.items.map((i) => i.name), ['Tata Salt']);
    expect(rest.next, isNull);
    expect(dearest.first.name, 'Amul Ghee');
    expect(dearest.first.pricePaise, 61950);
    expect(dearest.first.categoryName, 'Kirana');
    expect(await CatalogApi.countItems(categoryId: ids['Kirana']), 4);
    expect((await CatalogApi.items(search: 'salt')).single.name, 'Tata Salt');
  });

  test('stock: few left is a number, sold out is out, plenty is plenty',
      () async {
    final items = {
      for (final i in await CatalogApi.itemsByIds(
          [ids['Amul Ghee']!, ids['Tata Salt']!, ids['Old Stock']!]))
        i.name: i
    };

    expect(items['Amul Ghee']!.stock, 3);
    expect(items['Tata Salt']!.stock, plentyInStock);
    expect(items['Old Stock']!.inStock, isFalse);

    // The cart stops at what is left, before the API has to refuse.
    final cart = Cart();
    expect([for (var i = 0; i < 4; i++) cart.add(items['Amul Ghee']!)],
        [true, true, true, false]);
  });

  test('a private call without a login is "please sign in"', () async {
    signedInAs = null;
    final e = await OrderService.addresses()
        .then<Object?>((_) => null, onError: (Object e) => e);
    expect(userMessageFor(e!), sessionExpiredMessage);
  });

  test('a customer keeps addresses, orders, sees it, and cancels', () async {
    signedInAs = customer;
    final me = await CatalogApi.saveMyName('Asha Patel');
    expect(me.fullName, 'Asha Patel');
    expect((await CatalogApi.myProfile())!.id, me.id);

    final home = await OrderService.saveAddress(const Address(
        recipientName: 'Asha Patel',
        phone: '9876543210',
        line1: '12 Station Road',
        landmark: 'Near the temple',
        city: 'Anand',
        pincode: '388001',
        isDefault: true));
    final changed = await OrderService.saveAddress(Address(
        id: home.id,
        recipientName: 'Asha Patel',
        phone: '9876543210',
        line1: '14 Station Road',
        city: 'Anand',
        pincode: '388001',
        isDefault: true));
    expect(changed.line1, '14 Station Road');
    expect(changed.landmark ?? '', '', reason: 'the landmark was cleared');
    expect((await OrderService.addresses()).single.id, home.id);

    final key = OrderService.newOrderKey();
    Future<PlacedOrder> place() => OrderService.createOrder(
          orderKey: key,
          items: [
            {'item_id': ids['Tata Salt'], 'qty': 2},
            {'item_id': ids['Besan'], 'qty': 1},
          ],
          fulfillment: 'delivery',
          paymentMethod: 'cod',
          expectedTotalPaise: 14400,
          addressId: home.id,
          notes: 'Ring the bell',
        );
    final placed = await place();
    final again = await place();
    expect(placed.totalPaise, 14400);
    expect(again.id, placed.id, reason: 'same key, same order, not a second');

    final listed = await OrderService.myOrders().first;
    expect(listed.single.id, placed.id);
    expect(listed.single.status, OrderStatus.placed);

    final full = await OrderService.orderWithItems(placed.id);
    expect(full.lines.map((l) => '${l.name} x${formatQty(l.qty)}'),
        ['Besan x1', 'Tata Salt x2']);
    expect(full.address!.line1, '14 Station Road');
    expect(full.notes, 'Ring the bell');
    expect(full.paymentLabel, 'Cash/UPI on delivery');

    // The store moves it on; the app sees the new status on its next look.
    await staff.post<Map>('/orders/${placed.id}/status',
        data: {'status': 'confirmed'});
    expect((await OrderService.orderWithItems(placed.id)).status,
        OrderStatus.confirmed);

    // Too late to cancel now: the API says so in words for the customer.
    final refusal = await OrderService.cancel(placed.id)
        .then<Object?>((_) => null, onError: (Object e) => e);
    expect(refusal, isA<DioException>());
    expect(ApiException.from(refusal as DioException)!.status, 409);
    expect(userMessageFor(refusal), isNot(genericErrorMessage));

    await OrderService.deleteAddress(home.id!);
    expect(await OrderService.addresses(), isEmpty);
  });

  test('ordering more than is left is refused with the item named', () async {
    signedInAs = customer;
    final e = await OrderService.createOrder(
      orderKey: OrderService.newOrderKey(),
      items: [
        {'item_id': ids['Amul Ghee'], 'qty': 5}
      ],
      fulfillment: 'pickup',
      paymentMethod: 'cod',
      expectedTotalPaise: 5 * 61950,
    ).then<Object?>((_) => null, onError: (Object e) => e);

    final problem = ApiException.from(e as DioException)!;
    expect(problem.code, 'order.insufficient_stock');
    expect(userMessageFor(e), contains('Amul Ghee'));
  });

  test('an order placed and cancelled by the customer frees its stock',
      () async {
    signedInAs = customer;
    final placed = await OrderService.createOrder(
      orderKey: OrderService.newOrderKey(),
      items: [
        {'item_id': ids['Amul Ghee'], 'qty': 3}
      ],
      fulfillment: 'pickup',
      paymentMethod: 'cod',
      expectedTotalPaise: 3 * 61950,
    );
    expect((await CatalogApi.itemsByIds([ids['Amul Ghee']!])).single.inStock,
        isFalse);

    await OrderService.cancel(placed.id);

    expect((await OrderService.orderWithItems(placed.id)).status,
        OrderStatus.cancelled);
    expect((await CatalogApi.itemsByIds([ids['Amul Ghee']!])).single.stock, 3);
  });

  test('this phone registers for notifications and reports an error', () async {
    signedInAs = customer;
    ErrorReporter.install(app: 'customer', version: '9.9.9');
    addTearDown(ErrorReporter.resetForTest);
    final sent = <Object?>[];
    final real = ErrorReporter.sender;
    ErrorReporter.sender =
        (p) => real(p).then((_) => sent.add('ok'), onError: sent.add);

    logError(Exception('live test error $tag'), null, 'live_api_test');
    await Future<void>.delayed(const Duration(seconds: 1));

    expect(sent, ['ok']);
    final seen = await staff.get<Map>('/app-errors');
    expect('${seen.data}', contains('live test error $tag'));
  });
}

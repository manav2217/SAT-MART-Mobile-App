import 'dart:async';
import 'dart:math';

import 'package:sat_core/sat_core.dart';
import 'package:sat_core/api.dart' as gen;

class PlacedOrder {
  final String id;
  final int orderNo;
  final int totalPaise;

  /// Present only for online payment: what Razorpay Checkout needs to open.
  final Map<String, dynamic>? razorpay;

  PlacedOrder(this.id, this.orderNo, this.totalPaise, this.razorpay);
}

/// How often screens that show live order status ask the API again.
const orderRefreshEvery = Duration(seconds: 20);

class OrderService {
  /// A new random key for one attempt at placing an order. Sending the same
  /// key again (after a timeout, say) gives back the order already made
  /// instead of a second one.
  static String newOrderKey() {
    final random = Random.secure();
    return List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Places the order and, for online payment, starts the payment.
  ///
  /// The API works out prices and totals itself; [items] only says what and
  /// how many. [expectedTotalPaise] is the total the customer was shown: if
  /// prices changed since, the API refuses with `order.price_changed` (and
  /// the new total) instead of charging a different amount. Safe to call
  /// again with the same [orderKey] after a lost connection.
  static Future<PlacedOrder> createOrder({
    required String orderKey,
    required List<Map<String, dynamic>> items,
    required String fulfillment,
    required String paymentMethod,
    required int expectedTotalPaise,
    String? addressId,
    String? notes,
  }) async {
    final note = notes?.trim() ?? '';
    final order = await api.orders.placeOrder(
      storeId: AppConfig.storeId,
      idempotencyKey: orderKey,
      body: gen.OrderCreate(
        items: [
          for (final i in items)
            gen.CartLine(
                itemId: i['item_id'] as String,
                qty: gen.CartLineQty.fromJson(i['qty'])),
        ],
        fulfillment: gen.Fulfillment.fromJson(fulfillment),
        paymentMethod: gen.PaymentMethod.fromJson(paymentMethod),
        addressId: addressId,
        notes: note.isEmpty ? null : note,
        expectedTotalPaise: expectedTotalPaise,
      ),
    );
    final total = order.totalPaise;
    if (paymentMethod != 'online') {
      return PlacedOrder(order.id, order.orderNo, total, null);
    }

    final gen.CheckoutOut checkout;
    try {
      checkout = await api.payments.startPayment(orderId: order.id);
    } on DioException catch (e) {
      // The API refused (payments switched off meanwhile, say): free the
      // order's stock now rather than when the payment window runs out. After
      // a lost connection the order stays, and a retry with the same key
      // picks it up again.
      if (!isNetworkError(e)) {
        await cancel(order.id)
            .catchError((Object e) => logError(e, null, 'cancel unpayable'));
      }
      rethrow;
    }
    return PlacedOrder(order.id, order.orderNo, total, {
      'key_id': checkout.keyId,
      'amount': checkout.amountPaise,
      'currency': checkout.currency,
      'order_id': checkout.providerOrderId,
      'prefill': {
        if (checkout.prefillContact != null) 'contact': checkout.prefillContact,
        if (checkout.prefillEmail != null) 'email': checkout.prefillEmail,
      },
    });
  }

  static Future<void> verifyPayment({
    required String orderId,
    required String razorpayOrderId,
    required String paymentId,
    required String signature,
  }) async {
    await api.payments.verifyPayment(
      orderId: orderId,
      body: gen.PaymentResult(
        razorpayOrderId: razorpayOrderId,
        razorpayPaymentId: paymentId,
        razorpaySignature: signature,
      ),
    );
  }

  static Future<void> cancel(String orderId) async {
    await api.orders.cancelMyOrder(orderId: orderId);
  }

  /// The signed-in customer's latest orders at this store, newest first,
  /// asked for again every [orderRefreshEvery] while someone is listening.
  ///
  /// A failed first load is an error on the stream. A failed refresh is not:
  /// the list already on screen stays until the next one works.
  static Stream<List<Order>> myOrders({
    Duration every = orderRefreshEvery,
    Future<List<Order>> Function()? fetch,
  }) {
    final load = fetch ?? _latestOrders;
    late final StreamController<List<Order>> out;
    Timer? timer;
    var loaded = false;
    var busy = false;

    Future<void> tick() async {
      if (busy) return;
      busy = true;
      try {
        final orders = await load();
        loaded = true;
        if (!out.isClosed) out.add(orders);
      } catch (e, st) {
        if (!loaded && !out.isClosed) {
          out.addError(e, st);
        } else {
          logError(e, st, 'orders refresh');
        }
      } finally {
        busy = false;
      }
    }

    out = StreamController<List<Order>>(
      onListen: () {
        tick();
        timer = Timer.periodic(every, (_) => tick());
      },
      onCancel: () {
        timer?.cancel();
        return out.close();
      },
    );
    return out.stream;
  }

  static Future<List<Order>> _latestOrders() async {
    final page =
        await api.orders.listMyOrders(storeId: AppConfig.storeId, limit: 50);
    return page.items.map(orderFromSummary).toList();
  }

  static Future<Order> orderWithItems(String id) async =>
      orderFromApi(await api.orders.readMyOrder(orderId: id));

  // ---- addresses ----

  /// Default address first, as the API sends them.
  static Future<List<Address>> addresses() async =>
      (await api.addresses.listAddresses()).map(addressFromApi).toList();

  /// Making an address the default takes it off the others; the API does that.
  static Future<Address> saveAddress(Address a) async {
    final id = a.id;
    final saved = id == null
        ? await api.addresses.createAddress(body: addressToCreate(a))
        : await api.addresses
            .updateAddress(addressId: id, body: addressToPatch(a));
    return addressFromApi(saved);
  }

  static Future<void> deleteAddress(String id) async {
    await api.addresses.deleteAddress(addressId: id);
  }
}

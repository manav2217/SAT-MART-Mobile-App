import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  group('Item', () {
    test('parses a full row, including the joined category', () {
      final i = Item.fromJson({
        'id': 'i1',
        'external_id': '1001',
        'barcode': '8901058000276',
        'name': 'Tata Salt',
        'description': 'Iodised',
        'category_id': 'c1',
        'categories': {'name': 'Kirana'},
        'brand': 'Tata',
        'unit': '1 kg',
        'mrp': '28.00',
        'price': 27,
        'stock': '110',
        'gst_rate': 5,
        'image_url': 'https://x/y.jpg',
        'is_active': true,
        'is_featured': true,
        'discontinued': false,
        'source': 'turnover',
        'synced_at': '2026-11-28T05:00:00Z',
      });
      expect(i.categoryName, 'Kirana');
      expect(i.mrp, 28);
      expect(i.stock, 110);
      expect(i.isSynced, isTrue);
      expect(i.syncedAt, DateTime.utc(2026, 11, 28, 5));
    });

    test('toJson round trip', () {
      final i = Item(
          id: 'i1',
          name: 'Tata Salt',
          categoryName: 'Kirana',
          price: 27,
          mrp: 28,
          stock: 2.5,
          imageUrl: 'u',
          isFeatured: true,
          source: 'turnover',
          syncedAt: DateTime.utc(2026, 11, 28, 5));
      final back = Item.fromJson(i.toJson());
      expect(back.toJson(), i.toJson());
      expect(back.categoryName, 'Kirana');
      expect(back.syncedAt, DateTime.utc(2026, 11, 28, 5));
    });

    test('toJson without category leaves out the join', () {
      expect(const Item(id: 'a', name: 'a').toJson().containsKey('categories'),
          isFalse);
    });

    test('missing optional fields fall back to safe defaults', () {
      final i = Item.fromJson({'id': 'i1', 'name': 'Loose sugar'});
      expect(i.price, 0);
      expect(i.stock, 0);
      expect(i.isActive, isTrue);
      expect(i.isFeatured, isFalse);
      expect(i.source, 'manual');
      expect(i.categoryName, isNull);
      expect(i.inStock, isFalse);
    });

    test('discount percent', () {
      expect(
          const Item(id: 'a', name: 'a', mrp: 100, price: 90).discountPercent,
          10);
      expect(
          const Item(id: 'a', name: 'a', mrp: 305, price: 279).discountPercent,
          9);
    });

    test('no discount when price >= MRP or MRP missing', () {
      expect(
          const Item(id: 'a', name: 'a', mrp: 100, price: 100).discountPercent,
          0);
      expect(
          const Item(id: 'a', name: 'a', mrp: 90, price: 100).discountPercent,
          0);
      expect(
          const Item(id: 'a', name: 'a', mrp: 0, price: 10).discountPercent, 0);
    });

    test('fractional and negative stock', () {
      expect(const Item(id: 'a', name: 'a', stock: 0.5).inStock, isTrue);
      expect(const Item(id: 'a', name: 'a', stock: -2).inStock, isFalse);
    });
  });

  group('StoreSettings', () {
    test('free delivery at exactly the threshold', () {
      const s = StoreSettings(deliveryFee: 20, freeDeliveryAbove: 499);
      expect(s.deliveryFeeFor(498.99), 20);
      expect(s.deliveryFeeFor(499), 0);
      expect(s.deliveryFeeFor(10000), 0);
    });

    test('no threshold means fee always applies', () {
      const s = StoreSettings(deliveryFee: 30);
      expect(s.deliveryFeeFor(100000), 30);
    });

    test('zero threshold means always free', () {
      const s = StoreSettings(deliveryFee: 30, freeDeliveryAbove: 0);
      expect(s.deliveryFeeFor(0), 0);
    });

    test('empty row uses defaults', () {
      final s = StoreSettings.fromJson({});
      expect(s.storeName, 'SAT MART');
      expect(s.isOpen, isTrue);
      expect(s.freeDeliveryAbove, isNull);
      expect(s.deliveryPincodes, isEmpty);
    });

    test('pincodes stored as numbers become strings', () {
      final s = StoreSettings.fromJson({
        'delivery_pincodes': [380015, '380009']
      });
      expect(s.deliveryPincodes, ['380015', '380009']);
    });

    test('toJson round trip', () {
      const s = StoreSettings(
          storeName: 'X',
          phone: '9999999999',
          deliveryFee: 25,
          freeDeliveryAbove: 500,
          minOrderAmount: 100,
          deliveryPincodes: ['380015'],
          codEnabled: false);
      final back = StoreSettings.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
    });
  });

  group('Order', () {
    Map<String, dynamic> row([Map<String, dynamic> extra = const {}]) => {
          'id': 'o1',
          'order_no': 1001,
          'user_id': 'u1',
          'status': 'out_for_delivery',
          'fulfillment': 'delivery',
          'payment_method': 'cod',
          'payment_status': 'pending',
          'subtotal': 450,
          'delivery_fee': 20,
          'total': '470.00',
          'created_at': '2026-11-24T10:00:00Z',
          'order_items': [
            {'name': 'Tata Salt', 'price': 27, 'qty': 2, 'line_total': 54},
          ],
          ...extra,
        };

    test('parses a Supabase row', () {
      final o = Order.fromJson(row());
      expect(o.status, OrderStatus.outForDelivery);
      expect(o.total, 470);
      expect(o.lines.single.lineTotal, 54);
      expect(o.displayNo, '#1001');
      expect(o.isPaid, isFalse);
      expect(o.address, isNull);
    });

    test('parses the address snapshot', () {
      final o = Order.fromJson(row({
        'address': {
          'recipient_name': 'Asha',
          'phone': '9999999999',
          'line1': '12 Park St',
          'city': 'Ahmedabad',
          'pincode': '380015'
        }
      }));
      expect(o.address!.recipientName, 'Asha');
    });

    test('unknown status falls back to placed', () {
      expect(Order.fromJson(row({'status': 'teleported'})).status,
          OrderStatus.placed);
      expect(OrderStatus.parse(null), OrderStatus.placed);
    });

    test('missing order_items and created_at', () {
      final o = Order.fromJson(row({'order_items': null, 'created_at': null}));
      expect(o.lines, isEmpty);
      expect(o.createdAt, isNotNull);
    });

    test('order_no as double', () {
      expect(Order.fromJson(row({'order_no': 1002.0})).orderNo, 1002);
    });

    test('payment labels', () {
      expect(Order.fromJson(row()).paymentLabel, 'Cash/UPI on delivery');
      expect(Order.fromJson(row({'fulfillment': 'pickup'})).paymentLabel,
          'Pay at store');
      expect(Order.fromJson(row({'payment_method': 'online'})).paymentLabel,
          'Online payment');
      expect(Order.fromJson(row({'payment_status': 'paid'})).isPaid, isTrue);
    });

    test('every status value parses back to itself', () {
      for (final s in OrderStatus.values) {
        expect(OrderStatus.parse(s.value), s);
      }
    });

    test('open statuses', () {
      expect(OrderStatus.placed.isOpen, isTrue);
      expect(OrderStatus.packed.isOpen, isTrue);
      expect(OrderStatus.completed.isOpen, isFalse);
      expect(OrderStatus.cancelled.isOpen, isFalse);
      expect(OrderStatus.pendingPayment.isOpen, isFalse);
    });
  });

  group('Address', () {
    test('oneLine with every part', () {
      const a = Address(
          recipientName: 'Asha',
          phone: '9',
          line1: '12 Park St',
          line2: 'Flat 4',
          landmark: 'Temple',
          city: 'Ahmedabad',
          state: 'Gujarat',
          pincode: '380015');
      expect(a.oneLine,
          '12 Park St, Flat 4, Near Temple, Ahmedabad, Gujarat - 380015');
    });

    test('oneLine skips empty optional parts', () {
      const a = Address(
          recipientName: 'Asha',
          phone: '9',
          line1: '12 Park St',
          line2: '',
          landmark: '',
          city: 'Ahmedabad',
          state: '',
          pincode: '380015');
      expect(a.oneLine, '12 Park St, Ahmedabad - 380015');
    });

    test('fromJson with missing fields', () {
      final a = Address.fromJson({});
      expect(a.label, 'Home');
      expect(a.recipientName, '');
      expect(a.isDefault, isFalse);
    });

    test('toJson leaves out id', () {
      const a = Address(
          id: 'x',
          recipientName: 'A',
          phone: '9',
          line1: 'l',
          city: 'c',
          pincode: '380015');
      expect(a.toJson().containsKey('id'), isFalse);
      expect(Address.fromJson(a.toJson()).pincode, '380015');
    });
  });

  group('Profile', () {
    test('staff roles', () {
      expect(const Profile(id: '1', role: 'owner').isStaff, isTrue);
      expect(const Profile(id: '1', role: 'staff').isStaff, isTrue);
      expect(const Profile(id: '1').isStaff, isFalse);
      expect(const Profile(id: '1', role: 'OWNER').isStaff, isFalse,
          reason: 'roles are lower-case enum values');
    });

    test('dashboard access by role', () {
      const admin = Profile(id: '1', role: 'owner');
      const legacy = Profile(id: '1', role: 'staff');
      const rider = Profile(id: '1', role: 'delivery');
      const customer = Profile(id: '1');
      expect([admin.isAdmin, legacy.isAdmin, rider.isAdmin, customer.isAdmin],
          [true, true, false, false]);
      expect(rider.isDelivery, isTrue);
      expect(rider.isStaff, isFalse,
          reason: 'delivery must not get admin access');
      expect([
        admin.canUseDashboard,
        rider.canUseDashboard,
        customer.canUseDashboard
      ], [
        true,
        true,
        false
      ]);
      expect([
        admin.roleLabel,
        legacy.roleLabel,
        rider.roleLabel,
        customer.roleLabel
      ], [
        'Admin',
        'Admin',
        'Delivery',
        'Customer'
      ]);
      expect(const Profile(id: '1', role: 'weird').canUseDashboard, isFalse);
    });

    test('missing role means customer', () {
      expect(Profile.fromJson({'id': '1'}).role, 'customer');
    });
  });

  group('PromoBanner', () {
    test('parses a row', () {
      final b = PromoBanner.fromJson({
        'id': 'b1',
        'title': ' Diwali ',
        'image_url': 'https://x/b.jpg',
        'category_id': 'c1',
        'sort_order': 2.0,
        'is_active': false,
      });
      expect(b.title, 'Diwali');
      expect(b.sortOrder, 2);
      expect(b.isActive, isFalse);
    });

    test('blank title becomes null and defaults apply', () {
      final b =
          PromoBanner.fromJson({'id': 'b1', 'title': '   ', 'image_url': 'u'});
      expect(b.title, isNull);
      expect(b.categoryId, isNull);
      expect(b.sortOrder, 0);
      expect(b.isActive, isTrue);
    });

    test('toJson has only editable columns', () {
      const b = PromoBanner(id: 'b1', imageUrl: 'u', title: 't', sortOrder: 3);
      expect(b.toJson().keys.toSet(),
          {'title', 'image_url', 'category_id', 'sort_order', 'is_active'});
      expect(PromoBanner.fromJson({'id': 'b1', ...b.toJson()}).sortOrder, 3);
    });
  });

  group('ProductCategory', () {
    test('defaults', () {
      final c = ProductCategory.fromJson({'id': 'c', 'name': 'Dairy'});
      expect(c.sortOrder, 0);
      expect(c.isActive, isTrue);
    });

    test('sort_order as double', () {
      expect(
          ProductCategory.fromJson({'id': 'c', 'name': 'D', 'sort_order': 3.0})
              .sortOrder,
          3);
    });
  });
}

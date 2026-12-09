import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  group('Item', () {
    test('reads a cart saved by an older version (rupees)', () {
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
      expect((i.mrpPaise, i.pricePaise), (2800, 2700));
      expect(i.stock, 110);
      expect(i.isSynced, isTrue);
      expect(i.syncedAt, DateTime.utc(2026, 11, 28, 5));
    });

    test('toJson round trip', () {
      final i = Item(
          id: 'i1',
          name: 'Tata Salt',
          categoryName: 'Kirana',
          pricePaise: 2700,
          mrpPaise: 2800,
          stock: 2.5,
          imageUrl: 'u',
          isFeatured: true,
          source: 'turnover',
          syncedAt: DateTime.utc(2026, 11, 28, 5));
      final back = Item.fromJson(i.toJson());
      expect(back.toJson(), i.toJson());
      expect(back.categoryName, 'Kirana');
      expect(back.pricePaise, 2700);
      expect(back.syncedAt, DateTime.utc(2026, 11, 28, 5));
    });

    test('toJson without category leaves out the join', () {
      expect(const Item(id: 'a', name: 'a').toJson().containsKey('categories'),
          isFalse);
    });

    test('missing optional fields fall back to safe defaults', () {
      final i = Item.fromJson({'id': 'i1', 'name': 'Loose sugar'});
      expect(i.pricePaise, 0);
      expect(i.stock, 0);
      expect(i.isActive, isTrue);
      expect(i.isFeatured, isFalse);
      expect(i.source, 'manual');
      expect(i.categoryName, isNull);
      expect(i.inStock, isFalse);
    });

    test('discount percent', () {
      expect(
          const Item(id: 'a', name: 'a', mrpPaise: 10000, pricePaise: 9000)
              .discountPercent,
          10);
      expect(
          const Item(id: 'a', name: 'a', mrpPaise: 30500, pricePaise: 27900)
              .discountPercent,
          9);
    });

    test('no discount when price >= MRP or MRP missing', () {
      expect(
          const Item(id: 'a', name: 'a', mrpPaise: 10000, pricePaise: 10000)
              .discountPercent,
          0);
      expect(
          const Item(id: 'a', name: 'a', mrpPaise: 9000, pricePaise: 10000)
              .discountPercent,
          0);
      expect(
          const Item(id: 'a', name: 'a', mrpPaise: 000, pricePaise: 1000)
              .discountPercent,
          0);
    });

    test('fractional and negative stock', () {
      expect(const Item(id: 'a', name: 'a', stock: 0.5).inStock, isTrue);
      expect(const Item(id: 'a', name: 'a', stock: -2).inStock, isFalse);
    });
  });

  group('StoreSettings', () {
    test('free delivery at exactly the threshold', () {
      const s =
          StoreSettings(deliveryFeePaise: 2000, freeDeliveryAbovePaise: 49900);
      expect(s.deliveryFeeFor(49899), 2000);
      expect(s.deliveryFeeFor(49900), 0);
      expect(s.deliveryFeeFor(1000000), 0);
    });

    test('no threshold means fee always applies', () {
      const s = StoreSettings(deliveryFeePaise: 3000);
      expect(s.deliveryFeeFor(10000000), 3000);
    });

    test('zero threshold means always free', () {
      const s =
          StoreSettings(deliveryFeePaise: 3000, freeDeliveryAbovePaise: 0);
      expect(s.deliveryFeeFor(0), 0);
    });
  });

  group('Order', () {
    Order order({
      String fulfillment = 'delivery',
      String method = 'cod',
      String payment = 'pending',
    }) =>
        Order(
          id: 'o1',
          orderNo: 1001,
          userId: 'u1',
          status: OrderStatus.placed,
          fulfillment: fulfillment,
          paymentMethod: method,
          paymentStatus: payment,
          totalPaise: 47000,
          createdAt: DateTime.utc(2026, 11, 24),
        );

    test('unknown status falls back to placed', () {
      expect(OrderStatus.parse('teleported'), OrderStatus.placed);
      expect(OrderStatus.parse(null), OrderStatus.placed);
    });

    test('payment labels', () {
      expect(order().displayNo, '#1001');
      expect(order().paymentLabel, 'Cash/UPI on delivery');
      expect(order(fulfillment: 'pickup').paymentLabel, 'Pay at store');
      expect(order(method: 'online').paymentLabel, 'Online payment');
      expect(order().isPaid, isFalse);
      expect(order(payment: 'paid').isPaid, isTrue);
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

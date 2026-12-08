/// Turns what the API sends into the models the screens are written against.
///
/// The API speaks paise (whole numbers); the screens show rupees. Totals shown
/// before an order is placed are a preview: the API works out the real ones.
library;

import '../models/address.dart';
import '../models/banner.dart';
import '../models/category.dart';
import '../models/item.dart';
import '../models/order.dart';
import '../models/profile.dart';
import '../models/store_settings.dart';
import 'gen/exports.dart' as gen;

double rupeesFromPaise(int paise) => paise / 100;

/// What [Item.stock] holds when the shop has plenty: the API tells the number
/// left only when few are (`low_stock_qty`). It is also the most of one item
/// the API accepts in an order.
const plentyInStock = 1000.0;

Item itemFromApi(gen.ItemOut i, {String? categoryName}) => Item(
      id: i.id,
      name: i.name,
      description: i.description,
      categoryId: i.categoryId,
      categoryName: categoryName,
      brand: i.brand,
      unit: i.unit,
      barcode: i.barcode,
      mrp: rupeesFromPaise(i.mrpPaise),
      price: rupeesFromPaise(i.pricePaise),
      stock: !i.inStock
          ? 0
          : (double.tryParse(i.lowStockQty ?? '') ?? plentyInStock),
      imageUrl: i.imageUrl,
      isFeatured: i.isFeatured,
    );

ProductCategory categoryFromApi(gen.CategoryOut c) => ProductCategory(
      id: c.id,
      name: c.name,
      imageUrl: c.imageUrl,
      sortOrder: c.sortOrder,
    );

PromoBanner bannerFromApi(gen.BannerOut b, int position) {
  final title = b.title?.trim() ?? '';
  return PromoBanner(
    id: b.id,
    title: title.isEmpty ? null : title,
    imageUrl: b.imageUrl,
    categoryId: b.categoryId,
    sortOrder: position, // the API sends them already in display order
  );
}

StoreSettings settingsFromApi(gen.Storefront s) {
  final r = s.rules;
  final freeAbove = r.freeDeliveryAbovePaise;
  return StoreSettings(
    storeName: s.name,
    phone: r.phone,
    address: r.address,
    isOpen: r.isOpen,
    deliveryEnabled: r.deliveryEnabled,
    pickupEnabled: r.pickupEnabled,
    codEnabled: r.codEnabled,
    onlinePaymentEnabled: r.onlinePaymentEnabled,
    deliveryFee: rupeesFromPaise(r.deliveryFeePaise),
    freeDeliveryAbove: freeAbove == null ? null : rupeesFromPaise(freeAbove),
    minOrderAmount: rupeesFromPaise(r.minOrderPaise),
    deliveryPincodes: r.deliveryPincodes,
  );
}

Profile profileFromApi(gen.Me m) =>
    Profile(id: m.id, fullName: m.fullName, phone: m.phone, email: m.email);

Address addressFromApi(gen.AddressOut a) => Address(
      id: a.id,
      label: a.label,
      recipientName: a.recipientName,
      phone: a.phone,
      line1: a.line1,
      line2: a.line2,
      landmark: a.landmark,
      city: a.city,
      state: a.state,
      pincode: a.pincode,
      isDefault: a.isDefault,
    );

gen.AddressCreate addressToCreate(Address a) => gen.AddressCreate(
      label: a.label,
      recipientName: a.recipientName,
      phone: a.phone,
      line1: a.line1,
      line2: a.line2,
      landmark: a.landmark,
      city: a.city,
      state: a.state,
      pincode: a.pincode,
      isDefault: a.isDefault,
    );

/// A change sends only what is set, so an optional line that was cleared is
/// sent as empty text, which the screens already treat as "none".
gen.AddressPatch addressToPatch(Address a) => gen.AddressPatch(
      label: a.label,
      recipientName: a.recipientName,
      phone: a.phone,
      line1: a.line1,
      line2: a.line2 ?? '',
      landmark: a.landmark ?? '',
      city: a.city,
      state: a.state ?? '',
      pincode: a.pincode,
      isDefault: a.isDefault,
    );

/// A status this app version has never heard of (a newer API) is shown as
/// "Placed" rather than crashing the order list.
OrderStatus _status(gen.OrderStatus s) => OrderStatus.parse(s.toJson());

Order orderFromSummary(gen.OrderSummary o) => Order(
      id: o.id,
      orderNo: o.orderNo,
      userId: '',
      status: _status(o.status),
      fulfillment: o.fulfillment.toJson(),
      paymentMethod: o.paymentMethod.toJson(),
      paymentStatus: o.paymentStatus.toJson(),
      subtotal: rupeesFromPaise(o.totalPaise),
      deliveryFee: 0,
      total: rupeesFromPaise(o.totalPaise),
      createdAt: o.createdAt,
    );

Order orderFromApi(gen.OrderOut o) {
  final address = o.address;
  return Order(
    id: o.id,
    orderNo: o.orderNo,
    userId: '',
    status: _status(o.status),
    fulfillment: o.fulfillment.toJson(),
    paymentMethod: o.paymentMethod.toJson(),
    paymentStatus: o.paymentStatus.toJson(),
    subtotal: rupeesFromPaise(o.subtotalPaise),
    deliveryFee: rupeesFromPaise(o.deliveryFeePaise),
    total: rupeesFromPaise(o.totalPaise),
    address: address == null
        ? null
        : Address.fromJson(Map<String, dynamic>.from(address)),
    customerName: o.customerName,
    customerPhone: o.customerPhone,
    notes: o.notes,
    createdAt: o.createdAt,
    lines: [
      for (final l in o.items)
        OrderLine(
          itemId: l.itemId,
          name: l.name,
          unit: l.unit,
          price: rupeesFromPaise(l.pricePaise),
          mrp: rupeesFromPaise(l.mrpPaise),
          qty: double.tryParse(l.qty) ?? 0,
          lineTotal: rupeesFromPaise(l.lineTotalPaise),
        ),
    ],
  );
}

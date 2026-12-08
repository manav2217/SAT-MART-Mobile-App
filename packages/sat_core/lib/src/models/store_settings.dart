import '../format.dart';

class StoreSettings {
  final String storeName;
  final String? phone;
  final String? address;
  final bool isOpen;
  final bool deliveryEnabled;
  final bool pickupEnabled;
  final bool codEnabled;
  final bool onlinePaymentEnabled;
  final double deliveryFee;
  final double? freeDeliveryAbove;
  final double minOrderAmount;

  /// Empty = deliver anywhere.
  final List<String> deliveryPincodes;

  const StoreSettings({
    this.storeName = 'SAT MART',
    this.phone,
    this.address,
    this.isOpen = true,
    this.deliveryEnabled = true,
    this.pickupEnabled = true,
    this.codEnabled = true,
    this.onlinePaymentEnabled = true,
    this.deliveryFee = 0,
    this.freeDeliveryAbove,
    this.minOrderAmount = 0,
    this.deliveryPincodes = const [],
  });

  double deliveryFeeFor(double subtotal) {
    if (freeDeliveryAbove != null && subtotal >= freeDeliveryAbove!) return 0;
    return deliveryFee;
  }

  factory StoreSettings.fromJson(Map<String, dynamic> j) => StoreSettings(
        storeName: j['store_name'] as String? ?? 'SAT MART',
        phone: j['phone'] as String?,
        address: j['address'] as String?,
        isOpen: j['is_open'] as bool? ?? true,
        deliveryEnabled: j['delivery_enabled'] as bool? ?? true,
        pickupEnabled: j['pickup_enabled'] as bool? ?? true,
        codEnabled: j['cod_enabled'] as bool? ?? true,
        onlinePaymentEnabled: j['online_payment_enabled'] as bool? ?? true,
        deliveryFee: toDouble(j['delivery_fee']),
        freeDeliveryAbove: j['free_delivery_above'] == null
            ? null
            : toDouble(j['free_delivery_above']),
        minOrderAmount: toDouble(j['min_order_amount']),
        deliveryPincodes: (j['delivery_pincodes'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'store_name': storeName,
        'phone': phone,
        'address': address,
        'is_open': isOpen,
        'delivery_enabled': deliveryEnabled,
        'pickup_enabled': pickupEnabled,
        'cod_enabled': codEnabled,
        'online_payment_enabled': onlinePaymentEnabled,
        'delivery_fee': deliveryFee,
        'free_delivery_above': freeDeliveryAbove,
        'min_order_amount': minOrderAmount,
        'delivery_pincodes': deliveryPincodes,
      };
}

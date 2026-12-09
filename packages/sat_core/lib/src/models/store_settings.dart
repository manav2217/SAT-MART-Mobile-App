class StoreSettings {
  final String storeName;
  final String? phone;
  final String? address;
  final bool isOpen;
  final bool deliveryEnabled;
  final bool pickupEnabled;
  final bool codEnabled;
  final bool onlinePaymentEnabled;
  final int deliveryFeePaise;
  final int? freeDeliveryAbovePaise;
  final int minOrderPaise;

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
    this.deliveryFeePaise = 0,
    this.freeDeliveryAbovePaise,
    this.minOrderPaise = 0,
    this.deliveryPincodes = const [],
  });

  int deliveryFeeFor(int subtotalPaise) {
    final freeAbove = freeDeliveryAbovePaise;
    if (freeAbove != null && subtotalPaise >= freeAbove) return 0;
    return deliveryFeePaise;
  }
}

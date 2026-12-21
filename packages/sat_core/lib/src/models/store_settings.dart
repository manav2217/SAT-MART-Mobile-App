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

  /// Set while the shop is switched on but outside its opening hours: orders
  /// are still taken and wait until this time. Null while it is open.
  final DateTime? nextOpeningAt;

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
    this.nextOpeningAt,
  });

  /// When a shop outside its hours opens, if that is still ahead. The value
  /// comes from when the shop was last loaded, so it can have passed since.
  DateTime? opensLater({DateTime? now}) {
    final at = nextOpeningAt;
    if (!isOpen || at == null) return null;
    return at.isAfter(now ?? DateTime.now()) ? at : null;
  }

  int deliveryFeeFor(int subtotalPaise) {
    final freeAbove = freeDeliveryAbovePaise;
    if (freeAbove != null && subtotalPaise >= freeAbove) return 0;
    return deliveryFeePaise;
  }
}

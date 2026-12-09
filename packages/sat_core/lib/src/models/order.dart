import 'address.dart';

enum OrderStatus {
  pendingPayment('pending_payment', 'Awaiting payment'),
  placed('placed', 'Placed'),
  confirmed('confirmed', 'Confirmed'),
  packed('packed', 'Packed'),
  outForDelivery('out_for_delivery', 'Out for delivery'),
  readyForPickup('ready_for_pickup', 'Ready for pickup'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.value, this.label);
  final String value;
  final String label;

  static OrderStatus parse(String? v) => OrderStatus.values
      .firstWhere((s) => s.value == v, orElse: () => OrderStatus.placed);

  bool get isOpen =>
      this != completed && this != cancelled && this != pendingPayment;
}

class OrderLine {
  final String? itemId;
  final String name;
  final String? unit;
  final int pricePaise;
  final int mrpPaise;
  final double qty;
  final int lineTotalPaise;

  const OrderLine({
    this.itemId,
    required this.name,
    this.unit,
    required this.pricePaise,
    this.mrpPaise = 0,
    required this.qty,
    required this.lineTotalPaise,
  });
}

class Order {
  final String id;
  final int orderNo;
  final String userId;
  final OrderStatus status;

  /// 'delivery' | 'pickup'
  final String fulfillment;

  /// 'online' | 'cod'
  final String paymentMethod;

  /// 'pending' | 'paid' | 'failed' | 'refunded'
  final String paymentStatus;

  /// Null for a row of the order list, which carries only the total.
  final int? subtotalPaise;
  final int? deliveryFeePaise;
  final int totalPaise;
  final Address? address;
  final String? customerName;
  final String? customerPhone;
  final String? notes;
  final DateTime createdAt;
  final List<OrderLine> lines;

  const Order({
    required this.id,
    required this.orderNo,
    required this.userId,
    required this.status,
    required this.fulfillment,
    required this.paymentMethod,
    required this.paymentStatus,
    this.subtotalPaise,
    this.deliveryFeePaise,
    required this.totalPaise,
    this.address,
    this.customerName,
    this.customerPhone,
    this.notes,
    required this.createdAt,
    this.lines = const [],
  });

  bool get isDelivery => fulfillment == 'delivery';
  bool get isPaid => paymentStatus == 'paid';
  String get displayNo => '#$orderNo';
  String get paymentLabel => paymentMethod == 'cod'
      ? (isDelivery ? 'Cash/UPI on delivery' : 'Pay at store')
      : 'Online payment';
}

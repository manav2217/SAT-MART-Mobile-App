import '../format.dart';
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
  final double price;
  final double mrp;
  final double qty;
  final double lineTotal;

  const OrderLine({
    this.itemId,
    required this.name,
    this.unit,
    required this.price,
    this.mrp = 0,
    required this.qty,
    required this.lineTotal,
  });

  factory OrderLine.fromJson(Map<String, dynamic> j) => OrderLine(
        itemId: j['item_id'] as String?,
        name: j['name'] as String,
        unit: j['unit'] as String?,
        price: toDouble(j['price']),
        mrp: toDouble(j['mrp']),
        qty: toDouble(j['qty']),
        lineTotal: toDouble(j['line_total']),
      );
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
  final double subtotal;
  final double deliveryFee;
  final double total;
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
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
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

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'] as String,
        orderNo: (j['order_no'] as num).toInt(),
        userId: j['user_id'] as String,
        status: OrderStatus.parse(j['status'] as String?),
        fulfillment: j['fulfillment'] as String? ?? 'delivery',
        paymentMethod: j['payment_method'] as String? ?? 'cod',
        paymentStatus: j['payment_status'] as String? ?? 'pending',
        subtotal: toDouble(j['subtotal']),
        deliveryFee: toDouble(j['delivery_fee']),
        total: toDouble(j['total']),
        address: j['address'] is Map
            ? Address.fromJson(Map<String, dynamic>.from(j['address'] as Map))
            : null,
        customerName: j['customer_name'] as String?,
        customerPhone: j['customer_phone'] as String?,
        notes: j['notes'] as String?,
        createdAt: toDate(j['created_at']) ?? DateTime.now(),
        lines: (j['order_items'] as List? ?? [])
            .map((e) => OrderLine.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

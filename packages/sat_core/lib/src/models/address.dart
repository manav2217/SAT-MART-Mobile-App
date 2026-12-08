class Address {
  final String? id;
  final String label;
  final String recipientName;
  final String phone;
  final String line1;
  final String? line2;
  final String? landmark;
  final String city;
  final String? state;
  final String pincode;
  final bool isDefault;

  const Address({
    this.id,
    this.label = 'Home',
    required this.recipientName,
    required this.phone,
    required this.line1,
    this.line2,
    this.landmark,
    required this.city,
    this.state,
    required this.pincode,
    this.isDefault = false,
  });

  String get oneLine => [
        line1,
        if (line2?.isNotEmpty ?? false) line2,
        if (landmark?.isNotEmpty ?? false) 'Near $landmark',
        '${[
          city,
          if (state?.isNotEmpty ?? false) state
        ].join(', ')} - $pincode',
      ].join(', ');

  factory Address.fromJson(Map<String, dynamic> j) => Address(
        id: j['id'] as String?,
        label: j['label'] as String? ?? 'Home',
        recipientName: j['recipient_name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        line1: j['line1'] as String? ?? '',
        line2: j['line2'] as String?,
        landmark: j['landmark'] as String?,
        city: j['city'] as String? ?? '',
        state: j['state'] as String?,
        pincode: j['pincode'] as String? ?? '',
        isDefault: j['is_default'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'recipient_name': recipientName,
        'phone': phone,
        'line1': line1,
        'line2': line2,
        'landmark': landmark,
        'city': city,
        'state': state,
        'pincode': pincode,
        'is_default': isDefault,
      };
}

class Profile {
  final String id;
  final String? fullName;
  final String? phone;
  final String? email;

  /// 'customer' | 'staff' | 'owner' | 'delivery'
  final String role;

  const Profile(
      {required this.id,
      this.fullName,
      this.phone,
      this.email,
      this.role = 'customer'});

  /// Admin: full dashboard. ('staff' is the older name for the same access.)
  bool get isStaff => role == 'owner' || role == 'staff';
  bool get isAdmin => isStaff;

  /// Delivery person: sees only orders to deliver.
  bool get isDelivery => role == 'delivery';

  bool get canUseDashboard => isAdmin || isDelivery;

  /// Name of the role as shown in the dashboard.
  String get roleLabel => switch (role) {
        'owner' || 'staff' => 'Admin',
        'delivery' => 'Delivery',
        _ => 'Customer',
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        fullName: j['full_name'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        role: j['role'] as String? ?? 'customer',
      );
}

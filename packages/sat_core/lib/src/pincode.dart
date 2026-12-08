import 'dart:convert';

import 'package:http/http.dart' as http;

/// City, state and area names for an Indian pincode.
class PincodeInfo {
  final String pincode;
  final String city;
  final String state;

  /// Post office / locality names, e.g. "Manekbag", "Jodhpur Char Rasta".
  final List<String> areas;

  const PincodeInfo(
      {required this.pincode,
      required this.city,
      required this.state,
      required this.areas});
}

/// Looks up pincodes with India Post's free public API (no key needed).
/// Returns null when the pincode is unknown, the network fails, or it times out,
/// so callers can always fall back to manual entry.
class PincodeLookup {
  static final _cache = <String, PincodeInfo?>{};
  static http.Client client = http.Client();

  static bool isValid(String pin) => RegExp(r'^[1-9]\d{5}$').hasMatch(pin);

  static Future<PincodeInfo?> lookup(String pin) async {
    if (!isValid(pin)) return null;
    if (_cache.containsKey(pin)) return _cache[pin];
    try {
      final res = await client
          .get(Uri.parse('https://api.postalpincode.in/pincode/$pin'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final info = parse(pin, res.body);
      _cache[pin] = info;
      return info;
    } catch (_) {
      return null; // offline / timeout: don't cache, allow retry
    }
  }

  /// Parses the India Post response. Public for tests.
  static PincodeInfo? parse(String pin, String body) {
    final data = jsonDecode(body);
    if (data is! List || data.isEmpty) return null;
    final first = data.first as Map<String, dynamic>;
    final offices = first['PostOffice'];
    if (first['Status'] != 'Success' || offices is! List || offices.isEmpty) {
      return null;
    }
    final list = offices.cast<Map<String, dynamic>>();
    final city = (list.first['District'] as String?)?.trim() ?? '';
    final state = (list.first['State'] as String?)?.trim() ?? '';
    final areas = list
        .map((o) => (o['Name'] as String?)?.trim() ?? '')
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return PincodeInfo(pincode: pin, city: city, state: state, areas: areas);
  }
}

import '../format.dart';

class Item {
  final String id;
  final String? externalId;
  final String? barcode;
  final String name;
  final String? description;
  final String? categoryId;
  final String? categoryName;
  final String? brand;
  final String? unit;
  final int mrpPaise;
  final int pricePaise;
  final double stock;
  final double gstRate;
  final String? imageUrl;
  final bool isActive;
  final bool isFeatured;
  final bool discontinued;

  /// 'turnover' = synced from Turnover Center, 'manual' = added in dashboard.
  final String source;
  final DateTime? syncedAt;

  const Item({
    required this.id,
    required this.name,
    this.externalId,
    this.barcode,
    this.description,
    this.categoryId,
    this.categoryName,
    this.brand,
    this.unit,
    this.mrpPaise = 0,
    this.pricePaise = 0,
    this.stock = 0,
    this.gstRate = 0,
    this.imageUrl,
    this.isActive = true,
    this.isFeatured = false,
    this.discontinued = false,
    this.source = 'manual',
    this.syncedAt,
  });

  bool get inStock => stock > 0;
  bool get isSynced => source == 'turnover';

  int get discountPercent => mrpPaise > pricePaise && mrpPaise > 0
      ? (((mrpPaise - pricePaise) / mrpPaise) * 100).round()
      : 0;

  /// For the saved cart (read back by [Item.fromJson]).
  Map<String, dynamic> toJson() => {
        'id': id,
        'external_id': externalId,
        'barcode': barcode,
        'name': name,
        'description': description,
        'category_id': categoryId,
        if (categoryName != null) 'categories': {'name': categoryName},
        'brand': brand,
        'unit': unit,
        'mrp_paise': mrpPaise,
        'price_paise': pricePaise,
        'stock': stock,
        'gst_rate': gstRate,
        'image_url': imageUrl,
        'is_active': isActive,
        'is_featured': isFeatured,
        'discontinued': discontinued,
        'source': source,
        'synced_at': syncedAt?.toUtc().toIso8601String(),
      };

  factory Item.fromJson(Map<String, dynamic> j) => Item(
        id: j['id'] as String,
        externalId: j['external_id'] as String?,
        barcode: j['barcode'] as String?,
        name: j['name'] as String,
        description: j['description'] as String?,
        categoryId: j['category_id'] as String?,
        categoryName: (j['categories'] as Map?)?['name'] as String?,
        brand: j['brand'] as String?,
        unit: j['unit'] as String?,
        mrpPaise: _paise(j, 'mrp'),
        pricePaise: _paise(j, 'price'),
        stock: toDouble(j['stock']),
        gstRate: toDouble(j['gst_rate']),
        imageUrl: j['image_url'] as String?,
        isActive: j['is_active'] as bool? ?? true,
        isFeatured: j['is_featured'] as bool? ?? false,
        discontinued: j['discontinued'] as bool? ?? false,
        source: j['source'] as String? ?? 'manual',
        syncedAt: toDate(j['synced_at']),
      );
}

/// Carts saved by earlier versions hold rupees under `price` and `mrp`.
int _paise(Map<String, dynamic> j, String name) {
  final paise = j['${name}_paise'];
  if (paise is num) return paise.round();
  return (toDouble(j[name]) * 100).round();
}

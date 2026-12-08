class ProductCategory {
  final String id;
  final String name;
  final String? externalId;
  final String? imageUrl;
  final int sortOrder;
  final bool isActive;

  const ProductCategory({
    required this.id,
    required this.name,
    this.externalId,
    this.imageUrl,
    this.sortOrder = 0,
    this.isActive = true,
  });

  factory ProductCategory.fromJson(Map<String, dynamic> j) => ProductCategory(
        id: j['id'] as String,
        name: j['name'] as String,
        externalId: j['external_id'] as String?,
        imageUrl: j['image_url'] as String?,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        isActive: j['is_active'] as bool? ?? true,
      );
}

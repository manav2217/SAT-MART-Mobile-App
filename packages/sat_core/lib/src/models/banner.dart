/// Promotional image on the customer app's home screen (table `banners`).
/// Tapping it opens [categoryId]'s items when set.
class PromoBanner {
  final String id;
  final String? title;
  final String imageUrl;
  final String? categoryId;
  final int sortOrder;
  final bool isActive;

  const PromoBanner({
    required this.id,
    required this.imageUrl,
    this.title,
    this.categoryId,
    this.sortOrder = 0,
    this.isActive = true,
  });

  factory PromoBanner.fromJson(Map<String, dynamic> j) => PromoBanner(
        id: j['id'] as String,
        title: (j['title'] as String?)?.trim().isEmpty ?? true
            ? null
            : (j['title'] as String).trim(),
        imageUrl: j['image_url'] as String,
        categoryId: j['category_id'] as String?,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        isActive: j['is_active'] as bool? ?? true,
      );

  /// Columns staff can change (id and created_at are set by the database).
  Map<String, dynamic> toJson() => {
        'title': title,
        'image_url': imageUrl,
        'category_id': categoryId,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
}

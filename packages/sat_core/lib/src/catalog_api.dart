import 'package:dio/dio.dart' show DioException;

import 'api/api_client.dart';
import 'api/gen/exports.dart' as gen;
import 'api/mappers.dart';
import 'config.dart';
import 'models/banner.dart';
import 'models/category.dart';
import 'models/item.dart';
import 'models/profile.dart';
import 'models/store_settings.dart';

/// Sort orders offered on product lists.
enum ItemSort {
  name('Name (A–Z)'),
  priceLow('Price: low to high'),
  priceHigh('Price: high to low');

  const ItemSort(this.label);
  final String label;

  gen.ItemSort get _api => switch (this) {
        ItemSort.name => gen.ItemSort.name2,
        ItemSort.priceLow => gen.ItemSort.priceAsc,
        ItemSort.priceHigh => gen.ItemSort.priceDesc,
      };
}

/// One page of a product list. Pass [next] back to get the page after it;
/// null means this was the last one.
class ItemPage {
  const ItemPage(this.items, this.next);
  final List<Item> items;
  final String? next;
}

/// What the store sells, read from the API. Only items on sale are returned.
class CatalogApi {
  static String get _store => AppConfig.storeId;

  // Item answers carry the category's id; the detail screen shows its name.
  static Map<String, String> _categoryNames = const {};

  static Item _item(gen.ItemOut i) =>
      itemFromApi(i, categoryName: _categoryNames[i.categoryId]);

  static Future<List<ProductCategory>> categories() async {
    final rows = await api.catalogue.listCategories(storeId: _store);
    _categoryNames = {for (final c in rows) c.id: c.name};
    return rows.map(categoryFromApi).toList();
  }

  static Future<ItemPage> itemsPage({
    String? categoryId,
    String? search,
    bool featuredOnly = false,
    String? cursor,
    int limit = 40,
    ItemSort sort = ItemSort.name,
  }) async {
    final s = search?.trim() ?? '';
    final page = await api.catalogue.listItems(
      storeId: _store,
      categoryId: categoryId,
      q: s.isEmpty ? null : s,
      featured: featuredOnly ? true : null,
      sort: sort._api,
      limit: limit,
      cursor: cursor,
    );
    return ItemPage(page.items.map(_item).toList(), page.nextCursor);
  }

  /// The first [limit] items of a list (the home screen's offers row).
  static Future<List<Item>> items({
    String? categoryId,
    String? search,
    bool featuredOnly = false,
    int limit = 40,
    ItemSort sort = ItemSort.name,
  }) async =>
      (await itemsPage(
        categoryId: categoryId,
        search: search,
        featuredOnly: featuredOnly,
        limit: limit,
        sort: sort,
      ))
          .items;

  /// Current details of these items (a saved cart, "Reorder"). Items no
  /// longer on sale are left out.
  static Future<List<Item>> itemsByIds(List<String> ids) async {
    const perCall = 100; // the most the API takes at once
    final found = <Item>[];
    for (var i = 0; i < ids.length; i += perCall) {
      final end = i + perCall > ids.length ? ids.length : i + perCall;
      final page = await api.catalogue
          .listItems(storeId: _store, ids: ids.sublist(i, end), limit: perCall);
      found.addAll(page.items.map(_item));
    }
    return found;
  }

  /// Number of items customers can see in a category (or offers), for list headers.
  static Future<int> countItems(
      {String? categoryId, bool featuredOnly = false}) async {
    final answer = await api.catalogue.countItems(
      storeId: _store,
      categoryId: categoryId,
      featured: featuredOnly ? true : null,
    );
    return answer.count;
  }

  /// Home-screen banners, in display order.
  static Future<List<PromoBanner>> banners() async {
    final rows = await api.catalogue.listBanners(storeId: _store);
    return [
      for (var i = 0; i < rows.length; i++) bannerFromApi(rows[i], i),
    ];
  }

  static Future<StoreSettings> settings() async =>
      settingsFromApi(await api.tenancy.readStorefront(storeId: _store));

  /// The signed-in person, or null when nobody is signed in.
  static Future<Profile?> myProfile() async {
    try {
      return profileFromApi(await api.identity.readMe());
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return null;
      rethrow;
    }
  }

  static Future<Profile> saveMyName(String name) async => profileFromApi(
      await api.identity.updateMe(body: gen.MePatch(fullName: name)));
}

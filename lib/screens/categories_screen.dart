import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';
import '../widgets/cart_bar.dart';
import '../widgets/category_style.dart';
import '../widgets/search_pill.dart';
import '../widgets/status_views.dart';
import 'item_list_screen.dart';

/// Categories tab (Stitch "2. Categories", Kirana Modern): search pill, a
/// 3-column grid of white cards with icon circles, and a store promise card.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    void open(Widget w) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    Widget body;
    if (store.loading && store.categories.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (store.categories.isEmpty && store.error != null) {
      body = ErrorRetry(error: store.error!, onRetry: store.load);
    } else {
      body = RefreshIndicator(
        onRefresh: store.load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              sliver: SliverToBoxAdapter(
                child: SearchPill(
                    onTap: () => open(const ItemListScreen(
                        title: 'Search', searchMode: true))),
              ),
            ),
            if (store.categories.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child:
                      Text('No categories yet.', textAlign: TextAlign.center),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisExtent: 128,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: store.categories.length,
                  itemBuilder: (_, i) {
                    final c = store.categories[i];
                    return _CategoryTile(
                      category: c,
                      index: i,
                      onTap: () =>
                          open(ItemListScreen(title: c.name, categoryId: c.id)),
                    );
                  },
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              sliver: SliverToBoxAdapter(
                  child: _PromiseCard(settings: store.settings)),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      bottomNavigationBar: const CartBar(),
      body: Column(children: [const OfflineBanner(), Expanded(child: body)]),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final ProductCategory category;
  final int index;
  final VoidCallback onTap;
  const _CategoryTile(
      {required this.category, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = CategoryStyle.of(category, index);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration:
                    BoxDecoration(color: s.background, shape: BoxShape.circle),
                child: Icon(s.icon, color: s.foreground, size: 25),
              ),
              const SizedBox(height: 10),
              Text(
                category.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mint card under the grid. Only states things that are true for this
/// store (free-delivery threshold / pickup come from settings).
class _PromiseCard extends StatelessWidget {
  final StoreSettings settings;
  const _PromiseCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final free =
        settings.deliveryEnabled ? settings.freeDeliveryAbovePaise : null;
    final badge = free != null
        ? 'FREE DELIVERY ABOVE ${rupees(free)}'
        : settings.deliveryEnabled
            ? 'HOME DELIVERY'
            : 'STORE PICKUP';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: const ShapeDecoration(
                      color: SatColors.turmeric, shape: StadiumBorder()),
                  child: Text(badge, style: SatText.badge),
                ),
                const SizedBox(height: 10),
                Text('Your neighbourhood kirana',
                    style: t.titleLarge
                        ?.copyWith(color: SatColors.evergreen, fontSize: 18)),
                const SizedBox(height: 4),
                Text(
                    'Staples, snacks, cosmetics and daily needs from ${settings.storeName}.',
                    style: t.bodySmall
                        ?.copyWith(color: SatColors.evergreen, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white,
            child: Icon(
                settings.deliveryEnabled
                    ? Icons.local_shipping_outlined
                    : Icons.storefront_outlined,
                color: SatColors.evergreen),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../services/order_service.dart';
import '../store.dart';
import '../widgets/cart_bar.dart';
import '../widgets/category_style.dart';
import '../widgets/item_card.dart';
import '../widgets/search_pill.dart';
import '../widgets/status_views.dart';
import '../widgets/banner_carousel.dart';
import 'account_screen.dart';
import 'address_form_screen.dart';
import 'item_list_screen.dart';
import 'login_screen.dart';

/// Home (Stitch "1. Home", Kirana Modern): wordmark header, deliver-to card,
/// search, category circles, free-delivery card, Best Offers grid, cart bar.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Item>> _featured;
  int _seenVersion = 0;

  @override
  void initState() {
    super.initState();
    _featured = CatalogApi.items(featuredOnly: true, limit: 20);
  }

  Future<void> _refresh() async {
    final store = context.read<StoreState>();
    setState(() => _featured = CatalogApi.items(featuredOnly: true, limit: 20));
    await Future.wait([store.load(), _featured]);
  }

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    final t = Theme.of(context).textTheme;
    if (store.catalogVersion != _seenVersion) {
      // Owner changed items in the dashboard: refetch offers (keeps old list visible meanwhile).
      _seenVersion = store.catalogVersion;
      final next = CatalogApi.items(featuredOnly: true, limit: 20);
      next.then((_) {
        if (mounted) setState(() => _featured = next);
      }).catchError((_) {});
    }
    final s = store.settings;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 16,
        title: Image.asset(
          SatBrand.wordmarkClean,
          height: 30,
          semanticLabel: s.storeName,
          errorBuilder: (_, __, ___) => Text(s.storeName),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Account',
              onPressed: () => _open(const AccountScreen()),
              icon: const CircleAvatar(
                radius: 17,
                backgroundColor: SatColors.evergreen,
                child:
                    Icon(Icons.person_outline, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const CartBar(),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            const OfflineBanner(),
            if (!s.isOpen)
              const _Notice(
                icon: Icons.storefront_outlined,
                text:
                    'The store is closed right now. You can browse, but ordering is paused.',
              ),
            if (s.opensLater() case final opens?)
              _Notice(
                icon: Icons.schedule,
                text: 'The shop is closed now and opens at '
                    '${formatOpening(opens)}. You can still order: we start '
                    'on your order when we open.',
              ),
            if (store.error != null && !store.offline)
              Padding(
                  padding: const EdgeInsets.all(16), child: Text(store.error!)),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _DeliverToCard(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SearchPill(
                onTap: () => _open(
                    const ItemListScreen(title: 'Search', searchMode: true)),
              ),
            ),
            if (store.banners.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: BannerCarousel(
                  banners: store.banners,
                  onTap: (b) {
                    final c = store.categories
                        .where((c) => c.id == b.categoryId)
                        .firstOrNull;
                    if (c != null) {
                      _open(ItemListScreen(title: c.name, categoryId: c.id));
                    }
                  },
                ),
              ),
            if (store.categories.isNotEmpty)
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 0),
                  itemCount: store.categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 2),
                  itemBuilder: (_, i) {
                    final c = store.categories[i];
                    return CategoryCircle(
                      category: c,
                      index: i,
                      onTap: () => _open(
                          ItemListScreen(title: c.name, categoryId: c.id)),
                    );
                  },
                ),
              ),
            if (s.deliveryEnabled && s.freeDeliveryAbovePaise != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _FreeDeliveryCard(amount: s.freeDeliveryAbovePaise!),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
              child: Row(
                children: [
                  Expanded(child: Text('Best Offers', style: t.titleLarge)),
                  TextButton(
                    onPressed: () => _open(const ItemListScreen(
                        title: 'Best Offers', featuredOnly: true)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('See all'),
                        Icon(Icons.chevron_right, size: 18)
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FutureBuilder<List<Item>>(
              future: _featured,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done &&
                    !snap.hasData) {
                  return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()));
                }
                if (snap.hasError) {
                  WidgetsBinding.instance.addPostFrameCallback(
                      (_) => reportIfOffline(context, snap.error!));
                  return ErrorRetry(
                    error: snap.error!,
                    compact: true,
                    onRetry: () => setState(() => _featured =
                        CatalogApi.items(featuredOnly: true, limit: 20)),
                  );
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No offers right now.'));
                }
                return ItemGrid(items,
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0));
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// White pill search field (tap opens search).
class _FreeDeliveryCard extends StatelessWidget {
  final int amount;
  const _FreeDeliveryCard({required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFD1FAE5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_shipping_outlined, color: SatColors.evergreen),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
                'Free delivery above ${rupees(amount)} - applied automatically at checkout',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: SatColors.evergreen,
                    height: 1.35)),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: const ShapeDecoration(
                color: SatColors.turmeric, shape: StadiumBorder()),
            child: const Text('AUTO', style: SatText.badge),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Notice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(icon, color: scheme.onErrorContainer),
        const SizedBox(width: 10),
        Expanded(
            child:
                Text(text, style: TextStyle(color: scheme.onErrorContainer))),
      ]),
    );
  }
}

/// "Deliver to" card: shows the default saved address; tap to pick another,
/// add one, or sign in first.
class _DeliverToCard extends StatefulWidget {
  const _DeliverToCard();

  @override
  State<_DeliverToCard> createState() => _DeliverToCardState();
}

class _DeliverToCardState extends State<_DeliverToCard> {
  List<Address> _addresses = [];
  String? _userId;

  Address? get _selected => _addresses.isEmpty
      ? null
      : _addresses.firstWhere((a) => a.isDefault,
          orElse: () => _addresses.first);

  Future<void> _load() async {
    if (supa.auth.currentUser == null) {
      if (mounted) setState(() => _addresses = []);
      return;
    }
    try {
      final list = await OrderService.addresses();
      if (mounted) setState(() => _addresses = list);
    } catch (e) {
      logError(e, null, 'home_screen'); /* offline: keep what we have */
    }
  }

  Future<void> _addNew() async {
    final saved = await Navigator.push<Address>(
        context, MaterialPageRoute(builder: (_) => const AddressFormScreen()));
    if (saved != null) await _load();
  }

  Future<void> _onTap() async {
    if (supa.auth.currentUser == null) {
      if (await LoginScreen.ensureSignedIn(context)) await _load();
      return;
    }
    if (_addresses.isEmpty) return _addNew();
    if (!mounted) return;
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child:
                  Text('Deliver to', style: Theme.of(c).textTheme.titleLarge),
            ),
            for (final a in _addresses)
              ListTile(
                leading: Icon(
                    a.id == _selected?.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: SatColors.evergreen),
                title: Text('${a.label} · ${a.recipientName}'),
                subtitle: Text(a.oneLine,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(c, a),
              ),
            ListTile(
              leading: const Icon(Icons.add, color: SatColors.teal),
              title: const Text('Add new address'),
              onTap: () => Navigator.pop(c, 'new'),
            ),
          ],
        ),
      ),
    );
    if (picked == 'new') return _addNew();
    if (picked is Address && !picked.isDefault) {
      try {
        await OrderService.saveAddress(Address(
          id: picked.id,
          label: picked.label,
          recipientName: picked.recipientName,
          phone: picked.phone,
          line1: picked.line1,
          line2: picked.line2,
          landmark: picked.landmark,
          city: picked.city,
          state: picked.state,
          pincode: picked.pincode,
          isDefault: true,
        ));
      } catch (e) {
        logError(e, null, 'home_screen');
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = supa.auth.currentUser?.id;
    if (uid != _userId) {
      _userId = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    final a = _selected;
    final t = Theme.of(context).textTheme;
    final title = uid == null
        ? 'Sign in to set your address'
        : a == null
            ? 'Add a delivery address'
            : '${a.label} - ${[
                a.line1,
                a.line2
              ].where((x) => (x ?? '').isNotEmpty).join(', ')}';

    return StreamBuilder(
      stream: supa.auth.onAuthStateChange,
      builder: (context, _) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: SatColors.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0xFFD1FAE5),
                  child: Icon(Icons.location_on_outlined,
                      color: SatColors.evergreen, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Deliver to', style: t.bodySmall),
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleMedium),
                    ],
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: SatColors.teal),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

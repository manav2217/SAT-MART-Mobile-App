import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/push_service.dart';
import '../store.dart';
import '../services/order_service.dart';
import '../widgets/bill_summary.dart';
import '../widgets/status_views.dart';
import 'address_form_screen.dart';
import 'legal_screen.dart';
import 'splash_screen.dart' show appVersion;
import 'login_screen.dart';

/// Account (Stitch "12. Account", Kirana Modern): profile card, saved
/// addresses, store card with address/phone, help links and sign out.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<StoreState>().settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: StreamBuilder(
        stream: supa.auth.onAuthStateChange,
        builder: (context, _) {
          final user = supa.auth.currentUser;
          void push(Widget w) =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => w));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              if (user == null)
                const _SignInCard()
              else ...[
                const _ProfileCard(),
                const SizedBox(height: 12),
                _MenuCard(children: [
                  _MenuRow(
                    icon: Icons.location_on_outlined,
                    title: 'Saved addresses',
                    subtitle: 'Add, edit or remove delivery addresses',
                    onTap: () => push(const _AddressesScreen()),
                  ),
                ]),
              ],
              const SizedBox(height: 12),
              _StoreCard(settings: settings),
              const SizedBox(height: 12),
              _MenuCard(children: [
                _MenuRow(
                  icon: Icons.description_outlined,
                  title: 'Terms of use',
                  onTap: () => push(const LegalScreen(LegalDoc.terms)),
                ),
                const Divider(indent: 64),
                _MenuRow(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy policy',
                  onTap: () => push(const LegalScreen(LegalDoc.privacy)),
                ),
              ]),
              if (user != null) ...[
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _signOut(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.logout, color: Color(0xFFB91C1C)),
                            SizedBox(width: 8),
                            Text('Sign out',
                                style: TextStyle(
                                    fontFamily: SatFonts.body,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFB91C1C))),
                          ]),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text('${settings.storeName} · v$appVersion',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
            'You will need your mobile number and an OTP to sign in again.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    // Stop this phone getting the old account's order updates.
    await PushService.unregister();
    await supa.auth.signOut();
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xFFD1FAE5),
              child: Icon(Icons.person_outline,
                  color: SatColors.evergreen, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Welcome!', style: t.titleLarge),
                    Text('Sign in to order, track and save addresses.',
                        style: t.bodySmall),
                  ]),
            ),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => LoginScreen.ensureSignedIn(context),
              child: const Text('Sign in with mobile number'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ProfileCard extends StatefulWidget {
  const _ProfileCard();

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await CatalogApi.myProfile();
      if (mounted) setState(() => _profile = p);
    } catch (e) {
      logError(e, null, 'account_screen');
    }
  }

  Future<void> _editName() async {
    final c = TextEditingController(text: _profile?.fullName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Aarav Sharma'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      final saved = await CatalogApi.saveMyName(name);
      if (mounted) setState(() => _profile = saved);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  static String _initials(String? name) {
    final parts = (name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }

  static String _prettyPhone(String? raw) {
    final d = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (d.length < 10) return raw ?? '';
    final local = d.substring(d.length - 10);
    return '+91 ${local.substring(0, 5)} ${local.substring(5)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final user = supa.auth.currentUser;
    final name = _profile?.fullName;
    final initials = _initials(name);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: const Color(0xFFFFEDD5),
            child: initials.isEmpty
                ? const Icon(Icons.person_outline,
                    color: Color(0xFF9A5B00), size: 30)
                : Text(initials,
                    style: const TextStyle(
                        fontFamily: SatFonts.display,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF9A5B00))),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name?.isNotEmpty == true ? name! : 'Add your name',
                  style: t.titleLarge),
              Text(_prettyPhone(user?.phone ?? user?.email),
                  style: t.bodyMedium?.copyWith(color: SatColors.muted)),
            ]),
          ),
          IconButton.filledTonal(
            tooltip: 'Edit name',
            onPressed: _editName,
            style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFF2F4F6),
                foregroundColor: SatColors.ink),
            icon: const Icon(Icons.edit_outlined),
          ),
        ]),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final List<Widget> children;
  const _MenuCard({required this.children});

  @override
  Widget build(BuildContext context) =>
      Card(clipBehavior: Clip.antiAlias, child: Column(children: children));
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  const _MenuRow(
      {required this.icon,
      required this.title,
      this.subtitle,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(children: [
          CircleAvatar(
              radius: 20,
              backgroundColor: const Color(0xFFD1FAE5),
              child: Icon(icon, size: 21, color: SatColors.evergreen)),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.titleMedium),
              if (subtitle != null) Text(subtitle!, style: t.bodySmall),
            ]),
          ),
          const Icon(Icons.chevron_right, color: SatColors.muted),
        ]),
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  final StoreSettings settings;
  const _StoreCard({required this.settings});

  /// Opens the phone dialer with the store number. Falls back to copying the
  /// number if the device can't dial (e.g. a tablet without a SIM).
  static Future<void> _call(BuildContext context, String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: digits));
    } catch (e) {
      logError(e, null, 'account_screen');
    }
    if (ok) return;
    await Clipboard.setData(ClipboardData(text: phone));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Couldn't open the dialer. Store number copied.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final phone = settings.phone ?? '';
    final address = settings.address ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: SatColors.turmeric,
              child:
                  Icon(Icons.storefront_outlined, color: SatColors.evergreen),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('YOUR NEIGHBOURHOOD KIRANA',
                        style: t.labelSmall?.copyWith(
                            color: SatColors.teal, letterSpacing: 0.8)),
                    Text(settings.storeName, style: t.titleLarge),
                    Text('A unit of Shree Ashapura Traders',
                        style: t.bodySmall),
                  ]),
            ),
          ]),
          if (address.isNotEmpty || phone.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              decoration: BoxDecoration(
                  color: const Color(0xFFF6F7F9),
                  borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                if (address.isNotEmpty)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.location_on_outlined,
                        size: 20, color: SatColors.teal),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(address,
                            style: t.bodyMedium?.copyWith(height: 1.4))),
                  ]),
                if (address.isNotEmpty && phone.isNotEmpty)
                  const SizedBox(height: 10),
                if (phone.isNotEmpty)
                  Row(children: [
                    const Icon(Icons.call_outlined,
                        size: 20, color: SatColors.teal),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(phone,
                            style: t.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600))),
                    TextButton.icon(
                      onPressed: () => _call(context, phone),
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFD1FAE5),
                        foregroundColor: SatColors.evergreen,
                        shape: const StadiumBorder(),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.call, size: 16),
                      label: const Text('Call store'),
                    ),
                  ]),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class _AddressesScreen extends StatefulWidget {
  const _AddressesScreen();

  @override
  State<_AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<_AddressesScreen> {
  late Future<List<Address>> _future = OrderService.addresses();

  void _reload() => setState(() => _future = OrderService.addresses());

  Future<void> _open([Address? a]) async {
    final saved = await Navigator.push<Address>(context,
        MaterialPageRoute(builder: (_) => AddressFormScreen(existing: a)));
    if (saved != null) _reload();
  }

  Future<void> _delete(Address a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this address?'),
        content: Text(a.oneLine),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await OrderService.deleteAddress(a.id!);
      _reload();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      bottomNavigationBar: BottomActionBar(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _open(),
            icon: const Icon(Icons.add),
            label: const Text('Add new address'),
          ),
        ),
      ),
      body: FutureBuilder<List<Address>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError)
            return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircleAvatar(
                  radius: 40,
                  backgroundColor: Color(0xFFD1FAE5),
                  child: Icon(Icons.add_location_alt_outlined,
                      size: 36, color: SatColors.evergreen),
                ),
                const SizedBox(height: 14),
                Text('No saved addresses yet', style: t.titleLarge),
              ]),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              for (final a in list) ...[
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(a),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: const Color(0xFFD1FAE5),
                              child: Icon(
                                  switch (a.label) {
                                    'Home' => Icons.home_outlined,
                                    'Work' => Icons.work_outline,
                                    _ => Icons.bookmark_border,
                                  },
                                  size: 20,
                                  color: SatColors.evergreen),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Text(a.label, style: t.titleMedium),
                                      if (a.isDefault) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: const ShapeDecoration(
                                              color: Color(0xFFD1FAE5),
                                              shape: StadiumBorder()),
                                          child: Text('Default',
                                              style: t.labelSmall?.copyWith(
                                                  color: SatColors.evergreen)),
                                        ),
                                      ],
                                    ]),
                                    const SizedBox(height: 2),
                                    Text('${a.recipientName} · ${a.phone}',
                                        style: t.bodySmall),
                                    Text(a.oneLine,
                                        style: t.bodyMedium
                                            ?.copyWith(height: 1.4)),
                                  ]),
                            ),
                            IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.delete_outline,
                                  color: SatColors.muted),
                              onPressed: () => _delete(a),
                            ),
                          ]),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

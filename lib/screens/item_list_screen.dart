import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/status_views.dart';
import '../store.dart';

import '../widgets/cart_bar.dart';
import '../widgets/item_card.dart';

/// Items of a category, or search results. Loads more on scroll.
class ItemListScreen extends StatefulWidget {
  final String title;
  final String? categoryId;
  final bool searchMode;

  /// Only items marked as offers in the dashboard (Home > Best Offers > See all).
  final bool featuredOnly;
  const ItemListScreen(
      {super.key,
      required this.title,
      this.categoryId,
      this.searchMode = false,
      this.featuredOnly = false});

  @override
  State<ItemListScreen> createState() => _ItemListScreenState();
}

class _ItemListScreenState extends State<ItemListScreen> {
  static const _page = 40;
  final _scroll = ScrollController();
  final List<Item> _items = [];
  String _query = '';
  bool _loading = false;
  bool _hasMore = true;
  int _generation = 0;
  Object? _error;
  Timer? _debounce;
  int? _seenVersion;
  final _searchCtrl = TextEditingController();
  ItemSort _sort = ItemSort.name;
  int? _count;

  /// Where the next page starts; from the API's last answer.
  String? _next;

  /// Shown when a search finds nothing (tap fills the search box).
  static const _suggestions = ['atta', 'oil', 'salt', 'soap'];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _load();
      }
    });
    if (!widget.searchMode) {
      _load();
      _loadCount();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _generation++;
      _items.clear();
      _next = null;
      _hasMore = true;
      _loading = false;
    }
    if (_loading || !_hasMore) return;
    if (widget.searchMode && _query.trim().length < 2) {
      setState(() {});
      return;
    }
    final gen = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await CatalogApi.itemsPage(
        categoryId: widget.categoryId,
        featuredOnly: widget.featuredOnly,
        search: widget.searchMode ? _query : null,
        sort: _sort,
        cursor: _next,
        limit: _page,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _items.addAll(page.items);
        _next = page.next;
        _hasMore = page.next != null;
      });
    } catch (e) {
      if (mounted && gen == _generation) {
        setState(() => _error = e);
        reportIfOffline(context, e);
      }
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _loadCount() async {
    try {
      final n = await CatalogApi.countItems(
          categoryId: widget.categoryId, featuredOnly: widget.featuredOnly);
      if (mounted) setState(() => _count = n);
    } catch (e) {
      logError(e, null, 'item_list_screen'); /* header just omits the count */
    }
  }

  Future<void> _chooseSort() async {
    final picked = await showModalBottomSheet<ItemSort>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Sort by', style: Theme.of(c).textTheme.titleLarge),
            ),
            for (final o in ItemSort.values)
              ListTile(
                leading: Icon(
                    o == _sort
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: SatColors.evergreen),
                title: Text(o.label),
                onTap: () => Navigator.pop(c, o),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null && picked != _sort) {
      setState(() => _sort = picked);
      _load(reset: true);
    }
  }

  void _setQuery(String q) {
    _searchCtrl.value = TextEditingValue(
        text: q, selection: TextSelection.collapsed(offset: q.length));
    _onSearch(q);
  }

  void _onSearch(String q) {
    _query = q;
    setState(() {}); // update the clear button
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 350), () => _load(reset: true));
  }

  @override
  Widget build(BuildContext context) {
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion == null) {
      _seenVersion = version;
    } else if (version != _seenVersion) {
      _seenVersion = version;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
    }
    final t = Theme.of(context).textTheme;
    final q = _query.trim();
    Widget body;
    if (_error != null && _items.isEmpty) {
      body = ErrorRetry(error: _error!, onRetry: () => _load(reset: true));
    } else if (_items.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (widget.searchMode && q.length < 2) {
      body = _SearchHint(
          onPick: _setQuery,
          suggestions: _suggestions,
          prompt: 'Type at least 2 letters, or try:');
    } else if (_items.isEmpty) {
      body = widget.searchMode
          ? _SearchHint(onPick: _setQuery, suggestions: _suggestions, query: q)
          : const Center(child: Text('No items found'));
    } else {
      body = CustomScrollView(
        controller: _scroll,
        slivers: [
          if (!widget.searchMode) SliverToBoxAdapter(child: _listHeader(t)),
          if (widget.searchMode)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text:
                          'Showing ${_items.length}${_hasMore ? '+' : ''} result${_items.length == 1 ? '' : 's'} for ',
                      style: t.bodyMedium?.copyWith(color: SatColors.muted)),
                  TextSpan(text: '"$q"', style: t.titleMedium),
                ])),
              ),
            ),
          SliverToBoxAdapter(
            child: ItemGrid(_items,
                shrinkWrap: true, showBrand: widget.searchMode),
          ),
          if (_loading)
            const SliverToBoxAdapter(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()))),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: widget.searchMode
            ? Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: true,
                  onChanged: _onSearch,
                  textInputAction: TextInputAction.search,
                  style: t.bodyLarge,
                  decoration: InputDecoration(
                    hintText: 'Search atta, dal, lipstick, shampoo…',
                    prefixIcon: const Icon(Icons.search, color: SatColors.teal),
                    suffixIcon: q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => _setQuery(''),
                          ),
                    border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                        borderSide: BorderSide(color: SatColors.line)),
                    enabledBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                        borderSide: BorderSide(color: SatColors.line)),
                    focusedBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                        borderSide:
                            BorderSide(color: SatColors.teal, width: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              )
            : Text(widget.title),
      ),
      bottomNavigationBar: const CartBar(),
      body: Column(children: [const OfflineBanner(), Expanded(child: body)]),
    );
  }

  Widget _listHeader(TextTheme t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
        child: Row(
          children: [
            const Icon(Icons.storefront_outlined,
                size: 20, color: SatColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  _count == null ? '' : '$_count item${_count == 1 ? '' : 's'}',
                  style: t.bodyMedium?.copyWith(color: SatColors.muted)),
            ),
            OutlinedButton.icon(
              onPressed: _chooseSort,
              icon: const Icon(Icons.tune, size: 18),
              label: Text(_sort == ItemSort.name ? 'Sort' : _sort.label),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 38),
                side: const BorderSide(color: SatColors.line),
                foregroundColor: SatColors.ink,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ],
        ),
      );
}

/// Search prompt / empty state with tappable suggestion chips.
class _SearchHint extends StatelessWidget {
  final ValueChanged<String> onPick;
  final List<String> suggestions;
  final String? query;
  final String? prompt;
  const _SearchHint(
      {required this.onPick,
      required this.suggestions,
      this.query,
      this.prompt});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          decoration: BoxDecoration(
              color: const Color(0xFFF2F4F6),
              borderRadius: BorderRadius.circular(24)),
          child: Column(
            children: [
              if (query != null) ...[
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white,
                  child:
                      Icon(Icons.search_off, color: SatColors.muted, size: 28),
                ),
                const SizedBox(height: 14),
                Text("No items found for '$query'",
                    textAlign: TextAlign.center, style: t.titleMedium),
                const SizedBox(height: 6),
              ],
              Text(prompt ?? 'Try searching for atta, oil, salt, or soap',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: SatColors.muted)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final sug in suggestions)
                    ActionChip(
                      label: Text(sug),
                      labelStyle:
                          t.labelMedium?.copyWith(color: SatColors.evergreen),
                      onPressed: () => onPick(sug),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

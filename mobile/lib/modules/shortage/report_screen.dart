import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/catalog/catalog.dart';
import '../../core/catalog/category_style.dart';
import '../../core/coffee.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import 'report_sheet.dart';
import 'shortage.dart';

/// Made to report a shortage within seconds: tap a product, then tap how bad it is.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key, required this.appBar, this.floatingActionButton});
  final PreferredSizeWidget appBar;
  final Widget? floatingActionButton;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  /// Filter values next to the category names, which are never empty.
  static const _frequent = '';
  static const _all = ' ';

  /// With fewer frequent products than this the screen would open almost empty, so it opens with all of them.
  static const _minFrequent = 6;

  final _search = TextEditingController();

  /// Null until something is picked.
  String? _filter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    ref
      ..invalidate(productsProvider)
      ..invalidate(openReportsProvider);
    return ref.refresh(reportBoardProvider.future);
  }

  Future<void> _report(Product product, ShortageReport? open) async {
    // On the field itself; otherwise the keyboard comes back when the sheet closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final message = await showReportSheet(context, product, open);
    if (message == null || !mounted) return;
    ref.invalidate(openReportsProvider); // The board follows.
    setState(() {
      _search.clear();
      _filter = null;
    });
    showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.appBar,
    floatingActionButton: widget.floatingActionButton,
    body: AsyncList(value: ref.watch(reportBoardProvider), onRefresh: _refresh, builder: _board),
  );

  Widget _board(ReportBoard board) {
    final options = {
      if (board.frequent.isNotEmpty) _frequent: 'Sık bildirilenler',
      _all: 'Tümü',
      for (final product in board.products) product.category: product.category,
    };
    final filter = options.containsKey(_filter) ? _filter! : (board.frequent.length < _minFrequent ? _all : _frequent);
    final query = searchKey(_search.text.trim());
    final products = [
      for (final product in filter == _frequent ? board.frequent : board.products)
        if (filter == _frequent || filter == _all || product.category == filter)
          if (searchKey(product.name).contains(query)) product,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Ürün ara', prefixIcon: Icon(Icons.search)),
            // A search covers all products; a category can be picked afterwards to narrow it down.
            onChanged: (value) => setState(() => _filter = value.trim().isEmpty ? null : _all),
          ),
        ),
        FilterChips(
          options: options,
          selected: filter,
          iconOf: (value) => switch (value) {
            _frequent => Icons.star,
            _all => Icons.apps,
            _ => categoryStyle(value).icon,
          },
          onSelected: (value) => setState(() => _filter = value),
        ),
        Expanded(
          child: products.isEmpty
              ? const EmptyList(icon: Icons.search_off, text: 'Ürün bulunamadı.')
              : GridView.builder(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, widget.floatingActionButton == null ? 24 : 96),
                  physics: const AlwaysScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 40 + MediaQuery.textScalerOf(context).scale(48),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: products.length,
                  itemBuilder: (_, index) {
                    final product = products[index];
                    final open = board.open[product.id];
                    final tile = _Tile(product: product, open: open, onTap: () => _report(product, open));
                    // Only the first screenful comes in one by one; later tiles are there when scrolled to.
                    return index < 12 ? Appear(key: ValueKey(product.id), index: index, child: tile) : tile;
                  },
                ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.product, required this.open, required this.onTap});
  final Product product;
  final ShortageReport? open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = open?.level;
    return PressCard(
      color: level?.background,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                spacing: 10,
                children: [
                  level == null
                      ? CategoryIcon(product.category)
                      : IconCircle(icon: level.icon, color: level.foreground),
                  Expanded(
                    child: Text(
                      product.name,
                      maxLines: open == null ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        height: 1.25,
                        color: level?.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (open case final open?)
              Text(
                '${open.level.label} · ${open.status.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: level?.foreground),
              ),
          ],
        ),
      ),
    );
  }
}

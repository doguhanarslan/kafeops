import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'catalog.dart';
import 'category_style.dart';
import 'product_form_screen.dart';
import 'supplier_picker.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();

  /// Null shows every category.
  String? _category;
  var _onlyWithoutSupplier = false;

  /// Ids picked for assigning a supplier; null when not selecting.
  Set<String>? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _assignSupplier() async {
    final choice = await pickSupplier(context);
    if (choice == null || !mounted) return;
    final ids = _selected!.toList();
    final ok = await tryRun(context, () async {
      await ref.read(apiProvider).post('/products/assign-supplier', {
        'productIds': ids,
        'supplierId': choice.supplier?.id,
      });
      ref.invalidate(productsProvider);
    });
    if (!ok || !mounted) return;
    setState(() => _selected = null);
    showMessage(context, '${ids.length} ürünün tedarikçisi: ${choice.supplier?.name ?? 'yok'}');
  }

  void _toggle(Iterable<String> ids) => setState(() {
    final selected = _selected!;
    selected.containsAll(ids) ? selected.removeAll(ids) : selected.addAll(ids);
  });

  void _openForm([Product? product]) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ProductFormScreen(product: product)));

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final suppliers = {for (final s in ref.watch(suppliersProvider).value ?? <Supplier>[]) s.id: s.name};

    final categories = {for (final p in ref.watch(productsProvider).value ?? <Product>[]) p.category};
    // The chosen category disappears when its last product is moved.
    if (!categories.contains(_category)) _category = null;

    return PopScope(
      canPop: selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _selected = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(selected == null ? 'Ürünler' : '${selected.length} ürün seçildi'),
          actions: [
            TextButton(
              onPressed: () => setState(() => _selected = selected == null ? {} : null),
              child: Text(selected == null ? 'Seç' : 'Vazgeç'),
            ),
          ],
        ),
        floatingActionButton: selected == null
            ? FloatingActionButton.extended(
                onPressed: _openForm,
                icon: const Icon(Icons.add),
                label: const Text('Ürün ekle'),
              )
            : null,
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Ürün ara', prefixIcon: Icon(Icons.search)),
                controller: _search,
                // A search covers all categories; one can be picked afterwards to narrow it down.
                onChanged: (_) => setState(() => _category = null),
              ),
            ),
            const SizedBox(height: 4),
            FilterChips(
              options: {null: 'Tümü', for (final category in categories) category: category},
              selected: _category,
              iconOf: (category) => category == null ? Icons.apps : categoryStyle(category).icon,
              onSelected: (category) => setState(() => _category = category),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: FilterChip(
                  label: const Text('Tedarikçisi olmayanlar'),
                  selected: _onlyWithoutSupplier,
                  onSelected: (value) => setState(() => _onlyWithoutSupplier = value),
                ),
              ),
            ),
            Expanded(
              child: AsyncList(
                value: ref.watch(productsProvider),
                onRefresh: () => ref.refresh(productsProvider.future),
                builder: (products) => _list(products, suppliers),
              ),
            ),
            // In the body rather than bottomNavigationBar, which the keyboard would cover after a search.
            if (selected != null)
              SafeArea(
                top: false,
                minimum: const EdgeInsets.all(16),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: selected.isEmpty ? null : _assignSupplier,
                  child: const Text('Tedarikçi ata'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Product> products, Map<String, String> suppliers) {
    final query = searchKey(_search.text.trim());
    final byCategory = <String, List<Product>>{};
    for (final product in products) {
      if (_onlyWithoutSupplier && product.supplierId != null) continue;
      if (_category != null && product.category != _category) continue;
      if (!searchKey(product.name).contains(query)) continue;
      (byCategory[product.category] ??= []).add(product);
    }
    // One flat list of headers and products, so only the visible rows are built.
    final rows = [
      for (final entry in byCategory.entries) ...[entry, ...entry.value],
    ];
    if (rows.isEmpty) {
      return const EmptyList(icon: Icons.search_off, text: 'Ürün bulunamadı.');
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: rows.length,
      itemBuilder: (context, index) => switch (rows[index]) {
        final Product product => _productTile(product, suppliers),
        final MapEntry<String, List<Product>> category => _categoryHeader(category),
        _ => throw StateError('Unexpected row'),
      },
    );
  }

  Widget _categoryHeader(MapEntry<String, List<Product>> category) {
    final ids = category.value.map((p) => p.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
      child: Row(
        children: [
          Expanded(child: Text(category.key, style: Theme.of(context).textTheme.titleSmall)),
          if (_selected case final selected?)
            TextButton(
              onPressed: () => _toggle(ids),
              child: Text(selected.containsAll(ids) ? 'Seçimi kaldır' : 'Tümünü seç'),
            ),
        ],
      ),
    );
  }

  Widget _productTile(Product product, Map<String, String> suppliers) {
    final details = [
      product.unit.label,
      suppliers[product.supplierId] ?? 'Tedarikçi yok',
      if (!product.isActive) 'Kullanım dışı',
    ].join(' · ');
    return _selected == null
        ? ListTile(
            leading: CategoryIcon(product.category),
            title: Text(product.name),
            subtitle: Text(details),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openForm(product),
          )
        : CheckboxListTile(
            secondary: CategoryIcon(product.category),
            title: Text(product.name),
            subtitle: Text(details),
            value: _selected!.contains(product.id),
            onChanged: (_) => _toggle([product.id]),
          );
  }
}

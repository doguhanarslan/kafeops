import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/catalog/catalog.dart';
import '../../core/catalog/category_style.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import 'waste.dart';
import 'waste_sheet.dart';

/// Pick a product, then say how much of it was thrown away and why. Stays open for the next product.
class RecordWasteScreen extends ConsumerStatefulWidget {
  const RecordWasteScreen({super.key});

  @override
  ConsumerState<RecordWasteScreen> createState() => _RecordWasteScreenState();
}

class _RecordWasteScreenState extends ConsumerState<RecordWasteScreen> {
  final _search = TextEditingController();

  /// Null shows every category.
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _record(Product product) async {
    // On the field itself; otherwise the keyboard comes back when the sheet closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final message = await showWasteSheet(context, product);
    if (message == null || !mounted) return;
    ref.invalidate(wasteProvider); // The report may be open underneath.
    setState(_search.clear);
    showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Zayi ekle')),
    body: AsyncList(
      value: ref.watch(productsProvider),
      onRefresh: () => ref.refresh(productsProvider.future),
      builder: _list,
    ),
  );

  Widget _list(List<Product> all) {
    final active = all.where((p) => p.isActive);
    final categories = {for (final product in active) product.category};
    final category = categories.contains(_category) ? _category : null;
    final query = searchKey(_search.text.trim());
    final products = [
      for (final product in active)
        if (category == null || product.category == category)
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
            onChanged: (_) => setState(() => _category = null),
          ),
        ),
        FilterChips(
          options: {null: 'Tümü', for (final category in categories) category: category},
          selected: category,
          iconOf: (category) => category == null ? Icons.apps : categoryStyle(category).icon,
          onSelected: (category) => setState(() => _category = category),
        ),
        Expanded(
          child: products.isEmpty
              ? const EmptyList(icon: Icons.search_off, text: 'Ürün bulunamadı.')
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: products.length,
                  itemBuilder: (_, index) {
                    final product = products[index];
                    return ListTile(
                      leading: CategoryIcon(product.category),
                      title: Text(product.name),
                      subtitle: Text(product.category),
                      trailing: const Icon(Icons.add),
                      onTap: () => _record(product),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

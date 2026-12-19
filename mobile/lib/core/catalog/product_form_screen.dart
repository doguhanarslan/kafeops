import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'catalog.dart';
import 'supplier_picker.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product});

  /// Null when adding a new product.
  final Product? product;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  late final _name = TextEditingController(text: widget.product?.name);
  late var _category = widget.product?.category ?? '';
  late var _unit = widget.product?.unit ?? Unit.piece;
  late var _supplierId = widget.product?.supplierId;
  late var _isActive = widget.product?.isActive ?? true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final body = {
      'name': _name.text.trim(),
      'category': _category.trim(),
      'unit': _unit.api,
      'defaultSupplierId': _supplierId,
      'isActive': _isActive,
    };
    final api = ref.read(apiProvider);
    final product = widget.product;
    await (product == null ? api.post('/products', body) : api.put('/products/${product.id}', body));
    ref.invalidate(productsProvider);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickSupplier() async {
    final choice = await pickSupplier(context);
    if (choice != null && mounted) setState(() => _supplierId = choice.supplier?.id);
  }

  @override
  Widget build(BuildContext context) {
    final categories = {for (final p in ref.watch(productsProvider).value ?? <Product>[]) p.category};
    final supplier = ref.watch(suppliersProvider).value?.where((s) => s.id == _supplierId).firstOrNull;

    return FormPage(
      title: widget.product == null ? 'Ürün ekle' : 'Ürünü düzenle',
      children: [
        TextFormField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Ürün adı'),
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          validator: notEmpty,
        ),
        Autocomplete<String>(
          initialValue: TextEditingValue(text: _category),
          optionsBuilder: (value) => categories.where((c) => searchKey(c).contains(searchKey(value.text.trim()))),
          onSelected: (value) => _category = value,
          fieldViewBuilder: (context, controller, focusNode, _) => TextFormField(
            controller: controller,
            focusNode: focusNode,
            decoration: const InputDecoration(labelText: 'Kategori', helperText: 'Listeden seç veya yeni bir ad yaz'),
            textCapitalization: TextCapitalization.words,
            maxLength: 50,
            onChanged: (value) => _category = value,
            validator: notEmpty,
          ),
        ),
        const Text('Birim'),
        SegmentedButton<Unit>(
          showSelectedIcon: false,
          segments: [for (final unit in Unit.values) ButtonSegment(value: unit, label: Text(unit.label))],
          selected: {_unit},
          onSelectionChanged: (selected) => setState(() => _unit = selected.single),
        ),
        InkWell(
          onTap: _pickSupplier,
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Tedarikçi', suffixIcon: Icon(Icons.arrow_drop_down)),
            child: Text(supplier?.name ?? 'Tedarikçi yok'),
          ),
        ),
        if (widget.product != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kullanımda'),
            subtitle: const Text('Kapatırsan personel bu ürünü bildiremez.'),
            value: _isActive,
            onChanged: (value) => setState(() => _isActive = value),
          ),
        SubmitButton(label: 'Kaydet', onSubmit: _save),
      ],
    );
  }
}

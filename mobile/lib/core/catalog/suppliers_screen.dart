import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'catalog.dart';

class SuppliersScreen extends ConsumerWidget {
  const SuppliersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openForm([Supplier? supplier]) =>
        Navigator.push(context, MaterialPageRoute<Supplier>(builder: (_) => SupplierFormScreen(supplier: supplier)));

    return Scaffold(
      appBar: AppBar(title: const Text('Tedarikçiler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: openForm,
        icon: const Icon(Icons.add),
        label: const Text('Tedarikçi ekle'),
      ),
      body: AsyncList(
        value: ref.watch(suppliersProvider),
        onRefresh: () => ref.refresh(suppliersProvider.future),
        builder: (suppliers) => suppliers.isEmpty
            ? const EmptyList(
                icon: Icons.local_shipping,
                text: 'Henüz tedarikçi yok. Ekledikten sonra ürünlere atayabilirsin.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  for (final supplier in suppliers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: IconCircle(
                            icon: supplier.type == SupplierType.hq ? Icons.business : Icons.local_shipping,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(supplier.name),
                          subtitle: Text(
                            [supplier.type.label, if (supplier.phone != null) '+${supplier.phone}'].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openForm(supplier),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Pops with the saved supplier.
class SupplierFormScreen extends ConsumerStatefulWidget {
  const SupplierFormScreen({super.key, this.supplier});

  /// Null when adding a new supplier.
  final Supplier? supplier;

  @override
  ConsumerState<SupplierFormScreen> createState() => _SupplierFormScreenState();
}

class _SupplierFormScreenState extends ConsumerState<SupplierFormScreen> {
  late final _name = TextEditingController(text: widget.supplier?.name);
  late final _phone = TextEditingController(text: widget.supplier?.phone == null ? '' : '+${widget.supplier!.phone}');
  late var _type = widget.supplier?.type ?? SupplierType.external;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final body = {'name': _name.text.trim(), 'type': _type.api, 'whatsAppPhone': _phone.text.trim()};
    final api = ref.read(apiProvider);
    final supplier = widget.supplier;
    final saved = await (supplier == null ? api.post('/suppliers', body) : api.put('/suppliers/${supplier.id}', body));
    ref.invalidate(suppliersProvider);
    if (mounted) Navigator.pop(context, Supplier.fromJson(saved as Map<String, dynamic>));
  }

  Future<void> _delete() async {
    final supplier = widget.supplier!;
    final sure = await confirm(
      context,
      title: 'Tedarikçi silinsin mi?',
      text: '${supplier.name} silinecek. Ürünleri kalacak ama tedarikçisiz olacak.',
      action: 'Sil',
    );
    if (!sure || !mounted) return;
    final ok = await tryRun(context, () async {
      await ref.read(apiProvider).delete('/suppliers/${supplier.id}');
      ref
        ..invalidate(suppliersProvider)
        ..invalidate(productsProvider);
    });
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: widget.supplier == null ? 'Tedarikçi ekle' : 'Tedarikçiyi düzenle',
    actions: [
      if (widget.supplier != null) IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete), onPressed: _delete),
    ],
    children: [
      TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Tedarikçi adı'),
        textCapitalization: TextCapitalization.words,
        maxLength: 100,
        validator: notEmpty,
      ),
      SegmentedButton<SupplierType>(
        segments: [for (final type in SupplierType.values) ButtonSegment(value: type, label: Text(type.label))],
        selected: {_type},
        onSelectionChanged: (selected) => setState(() => _type = selected.single),
      ),
      TextFormField(
        controller: _phone,
        decoration: const InputDecoration(
          labelText: 'WhatsApp numarası (isteğe bağlı)',
          helperText: 'Sipariş listesini göndermek için kullanılır',
        ),
        keyboardType: TextInputType.phone,
      ),
      SubmitButton(label: 'Kaydet', onSubmit: _save),
    ],
  );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../coffee.dart';
import '../models.dart';
import '../widgets.dart';
import 'catalog.dart';
import 'suppliers_screen.dart';

/// Null when dismissed. A choice with a null supplier means "no supplier".
Future<({Supplier? supplier})?> pickSupplier(BuildContext context) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _SupplierPicker(),
);

class _SupplierPicker extends ConsumerWidget {
  const _SupplierPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(suppliersProvider)
      .when(
        skipLoadingOnReload: true,
        loading: () => const SizedBox(height: 200, child: Center(child: BeanSpinner())),
        error: (error, _) => ErrorRetry(error: error, onRetry: () => ref.invalidate(suppliersProvider)),
        data: (suppliers) => ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Yeni tedarikçi ekle'),
              onTap: () async {
                final created = await Navigator.push(
                  context,
                  MaterialPageRoute<Supplier>(builder: (_) => const SupplierFormScreen()),
                );
                if (created != null && context.mounted) Navigator.pop(context, (supplier: created));
              },
            ),
            const Divider(),
            for (final supplier in suppliers)
              ListTile(
                title: Text(supplier.name),
                subtitle: Text(supplier.type.label),
                onTap: () => Navigator.pop(context, (supplier: supplier)),
              ),
            ListTile(title: const Text('Tedarikçi yok'), onTap: () => Navigator.pop(context, (supplier: null))),
          ],
        ),
      );
}

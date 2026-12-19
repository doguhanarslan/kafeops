import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/catalog/category_style.dart';
import '../../core/models.dart';
import '../../core/quantity_field.dart';
import '../../core/widgets.dart';
import 'waste.dart';

/// Returns the message to show afterwards, or null when nothing was saved.
Future<String?> showWasteSheet(BuildContext context, Product product) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _WasteSheet(product: product),
);

class _WasteSheet extends ConsumerStatefulWidget {
  const _WasteSheet({required this.product});
  final Product product;

  @override
  ConsumerState<_WasteSheet> createState() => _WasteSheetState();
}

class _WasteSheetState extends ConsumerState<_WasteSheet> {
  final _quantity = TextEditingController(text: '1');
  final _note = TextEditingController();

  /// Starts with the usual one; a product counted in packs can still be wasted by the piece.
  late var _unit = widget.product.unit;
  WasteReason? _reason;
  var _busy = false;

  /// Shown inside the sheet, because a snack bar would be hidden behind it.
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final product = widget.product;
    final quantity = parseQuantity(_quantity.text);
    final reason = _reason;
    if (quantity == null || reason == null) {
      setState(() => _error = quantity == null ? 'Geçerli bir miktar yaz.' : 'Nedenini seç.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).post('/waste', {
        'productId': product.id,
        'quantity': quantity,
        'unit': _unit.api,
        'reason': reason.api,
        'note': _note.text.trim(),
      });
      if (mounted) {
        Navigator.pop(context, 'Zayi kaydedildi: ${product.name}, ${formatQuantity(quantity)} ${_unit.label}');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            spacing: 12,
            children: [
              CategoryIcon(widget.product.category),
              Expanded(child: Text(widget.product.name, style: theme.textTheme.headlineSmall)),
            ],
          ),
          QuantityField(label: 'Ne kadar?', controller: _quantity, unit: _unit),
          UnitChips(selected: _unit, onSelected: (unit) => setState(() => _unit = unit)),
          Text('Neden?', style: theme.textTheme.titleSmall),
          Wrap(
            spacing: 8,
            children: [
              for (final reason in WasteReason.values)
                ChoiceChip(
                  avatar: Icon(reason.icon),
                  label: Text(reason.label),
                  selected: reason == _reason,
                  onSelected: (_) => setState(() {
                    _reason = reason;
                    _error = null;
                  }),
                ),
            ],
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)'),
            textCapitalization: TextCapitalization.sentences,
            maxLength: 300,
            buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
          ),
          if (_error case final error?)
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Kaydet')),
        ],
      ),
    );
  }
}

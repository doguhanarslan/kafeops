import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/catalog/category_style.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import 'shortage.dart';

/// Returns the message to show afterwards, or null when nothing was sent.
Future<String?> showReportSheet(BuildContext context, Product product, ShortageReport? open) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _ReportSheet(product: product, open: open),
);

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.product, required this.open});
  final Product product;

  /// The report that already covers this product, if any.
  final ShortageReport? open;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _quantity = TextEditingController(text: '1');
  final _note = TextEditingController();
  var _busy = false;

  /// Shown inside the sheet, because a snack bar would be hidden behind it.
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _quantityValue => double.tryParse(_quantity.text.trim().replaceAll(',', '.'));

  void _step(int change) {
    final value = (_quantityValue ?? 0) + change;
    if (value <= 0 || value > 99999) return;
    final text = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString().replaceAll('.', ',');
    setState(() => _quantity.text = text);
  }

  Future<void> _send(ShortageLevel level) async {
    final quantity = _quantityValue;
    if (quantity == null || quantity < 0.01 || quantity > 99999) {
      setState(() => _error = 'Geçerli bir miktar yaz.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? message;
    String? error;
    try {
      final json = await ref.read(apiProvider).post('/shortages', {
        'productId': widget.product.id,
        'level': level.api,
        'quantity': quantity,
        'note': _note.text.trim(),
      });
      final report = ShortageReport.fromJson(json as Map<String, dynamic>);
      final next = switch (report.status) {
        ShortageStatus.reported => 'Müdür onayı bekleniyor.',
        ShortageStatus.approved => 'Sipariş listesinde.',
        _ => 'Siparişi verilmişti.',
      };
      message = '${report.productName}: ${report.level.label}. $next';
    } on ApiException catch (e) {
      // Someone else was faster; the list is refreshed and shows their report.
      if (e.body?['report'] case final Map<String, dynamic> report when e.code == 'already_reported') {
        message = 'Zaten bildirildi: ${ShortageReport.fromJson(report).whoAndWhen}';
      } else {
        error = errorText(e);
      }
    }
    if (!mounted) return;
    if (message != null) {
      Navigator.pop(context, message);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final open = widget.open;
    Widget levelButton(ShortageLevel level, String label, Color background, Color foreground) => FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(72),
        backgroundColor: background,
        foregroundColor: foreground,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      onPressed: _busy ? null : () => _send(level),
      icon: Icon(level.icon),
      label: Text(label),
    );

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
          if (open != null) ...[
            Text('Zaten bildirildi: ${open.whoAndWhen}\n${open.level.label} · ${open.status.label}'),
            if (open.level == ShortageLevel.low)
              levelButton(ShortageLevel.out, 'Tamamen bitti', colors.error, colors.onError),
          ] else ...[
            Row(
              spacing: 12,
              children: [
                const Expanded(child: Text('İstenen miktar')),
                IconButton.filledTonal(tooltip: 'Azalt', onPressed: () => _step(-1), icon: const Icon(Icons.remove)),
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: _quantity,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                IconButton.filledTonal(tooltip: 'Artır', onPressed: () => _step(1), icon: const Icon(Icons.add)),
                Text(widget.product.unit.label),
              ],
            ),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)'),
              textCapitalization: TextCapitalization.sentences,
              maxLength: 300,
              buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
            ),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: levelButton(ShortageLevel.low, 'Azaldı', const Color(0xFFF5B942), const Color(0xFF3D2600)),
                ),
                Expanded(child: levelButton(ShortageLevel.out, 'Bitti', colors.error, colors.onError)),
              ],
            ),
          ],
          if (_error case final error?)
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.error),
            ),
        ],
      ),
    );
  }
}

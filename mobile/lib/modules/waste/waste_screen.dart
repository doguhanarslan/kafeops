import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/catalog/category_style.dart';
import '../../core/period.dart';
import '../../core/widgets.dart';
import 'record_waste_screen.dart';
import 'waste.dart';

/// What was thrown away in a day, week or month, added up per product.
class WasteScreen extends ConsumerStatefulWidget {
  const WasteScreen({super.key, required this.canEdit});
  final bool canEdit;

  @override
  ConsumerState<WasteScreen> createState() => _WasteScreenState();
}

class _WasteScreenState extends ConsumerState<WasteScreen> {
  final _search = TextEditingController();
  var _span = Span.day;
  var _day = DateUtils.dateOnly(DateTime.now());

  /// Null shows everything.
  String? _category;
  WasteReason? _reason;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _delete(WasteEntry entry) async {
    final sure = await confirm(
      context,
      title: 'Kayıt silinsin mi?',
      text: '${entry.productName}, ${totalAmount([entry])}. Bu geri alınamaz.',
      action: 'Sil',
    );
    if (!sure || !mounted) return;
    final ok = await tryRun(context, () async => ref.read(apiProvider).delete('/waste/${entry.id}'));
    if (!mounted) return;
    ref.invalidate(wasteProvider);
    if (ok) showMessage(context, 'Kayıt silindi.');
  }

  @override
  Widget build(BuildContext context) {
    final provider = wasteProvider(_span.periodOf(_day));
    return Scaffold(
      appBar: AppBar(title: const Text('Zayi')),
      floatingActionButton: widget.canEdit
          ? FloatingActionButton.extended(
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RecordWasteScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Zayi ekle'),
            )
          : null,
      body: Column(
        children: [
          PeriodPicker(
            span: _span,
            day: _day,
            onChanged: (span, day) => setState(() {
              _span = span;
              _day = day;
            }),
          ),
          Expanded(
            child: AsyncList(
              value: ref.watch(provider),
              onRefresh: () => ref.refresh(provider.future),
              builder: _report,
            ),
          ),
        ],
      ),
    );
  }

  Widget _report(List<WasteEntry> all) {
    if (all.isEmpty) return const EmptyList(icon: Icons.delete_outline, text: 'Bu dönemde zayi kaydı yok.');

    final categories = {for (final entry in all) entry.category}.toList()..sort();
    final reasons = {for (final entry in all) entry.reason};
    // A filter picked in another period may not exist in this one.
    final category = categories.contains(_category) ? _category : null;
    final reason = reasons.contains(_reason) ? _reason : null;
    final query = searchKey(_search.text.trim());
    final shown = [
      for (final entry in all)
        if (category == null || entry.category == category)
          if (reason == null || entry.reason == reason)
            if (searchKey(entry.productName).contains(query)) entry,
    ];
    final byProduct = <String, List<WasteEntry>>{};
    for (final entry in shown) {
      (byProduct[entry.productId] ??= []).add(entry);
    }
    // Amounts in different units cannot be compared, so the most often wasted product comes first.
    final products = byProduct.values.toList()..sort((a, b) => b.length.compareTo(a.length));

    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Ürün ara', prefixIcon: Icon(Icons.search)),
            onChanged: (_) => setState(() {}),
          ),
        ),
        FilterChips(
          options: {null: 'Tümü', for (final category in categories) category: category},
          selected: category,
          iconOf: (category) => category == null ? Icons.apps : categoryStyle(category).icon,
          onSelected: (value) => setState(() => _category = value),
        ),
        FilterChips(
          options: {
            null: 'Tüm nedenler',
            for (final reason in WasteReason.values)
              if (reasons.contains(reason)) reason: reason.label,
          },
          selected: reason,
          iconOf: (reason) => reason?.icon ?? Icons.filter_list,
          onSelected: (value) => setState(() => _reason = value),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: shown.isEmpty
              ? const Text('Aramana uyan kayıt yok.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Toplam zayi · ${shown.length} kayıt', style: theme.textTheme.titleSmall),
                    Text(totalAmount(shown), style: theme.textTheme.headlineSmall),
                  ],
                ),
        ),
        for (final entries in products)
          Padding(
            key: ValueKey(entries.first.productId),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _ProductCard(entries: entries, onDelete: widget.canEdit ? _delete : null),
          ),
      ],
    );
  }
}

/// Total of one product; opens to show each entry.
class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.entries, required this.onDelete});
  final List<WasteEntry> entries;
  final ValueChanged<WasteEntry>? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final product = entries.first;
    final reasons = {for (final entry in entries) entry.reason.label};
    return Card(
      child: ExpansionTile(
        key: PageStorageKey(product.productId),
        shape: const Border(),
        leading: CategoryIcon(product.category),
        title: Text(product.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
        // Not at the end of the row: with several units the total can be long.
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              totalAmount(entries),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.error),
            ),
            Text('${entries.length} kayıt · ${reasons.join(', ')}'),
          ],
        ),
        children: [
          for (final entry in entries)
            ListTile(
              leading: Icon(entry.reason.icon),
              title: Text('${totalAmount([entry])} · ${entry.reason.label}'),
              subtitle: Text(
                [
                  '${entry.recordedBy}, ${dayAndTime(entry.recordedAt)}',
                  if (entry.note case final note?) 'Not: $note',
                ].join('\n'),
              ),
              trailing: onDelete == null
                  ? null
                  : IconButton(
                      tooltip: 'Sil',
                      onPressed: () => onDelete!(entry),
                      icon: const Icon(Icons.delete_outline),
                    ),
            ),
        ],
      ),
    );
  }
}

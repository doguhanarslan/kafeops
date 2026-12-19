import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/period.dart';
import '../../core/quantity_field.dart';
import '../../core/widgets.dart';
import 'shortage.dart';
import 'status_card.dart';

class OrderItem {
  OrderItem.fromJson(Map<String, dynamic> json)
    : reportId = json['reportId'] as String,
      productName = json['productName'] as String,
      unit = Unit.parse(json['unit'] as String),
      quantity = (json['quantity'] as num).toDouble(),
      level = ShortageLevel.parse(json['level'] as String);

  final String reportId;
  final String productName;
  final Unit unit;
  final double quantity;
  final ShortageLevel level;

  String get amount => '${formatQuantity(quantity)} ${unit.label}';
}

/// Approved products to order from one supplier.
class OrderGroup {
  OrderGroup.fromJson(Map<String, dynamic> json)
    : supplierId = json['supplierId'] as String?,
      supplierName = json['supplierName'] as String?,
      supplierType = json['supplierType'] == null ? null : SupplierType.parse(json['supplierType'] as String),
      items = parseList(json['items'], OrderItem.fromJson);

  /// Null for products without a supplier.
  final String? supplierId;
  final String? supplierName;
  final SupplierType? supplierType;
  final List<OrderItem> items;

  /// The order as text. Headquarters gets only the lines, because they are pasted into its portal.
  String message(String branchName) => [
    if (supplierType != SupplierType.hq) 'Merhaba, $branchName siparişi:',
    for (final item in items) '- ${item.productName}: ${item.amount}',
  ].join('\n');
}

/// Follows the open reports, so reloading those reloads this as well.
final orderListProvider = FutureProvider.autoDispose((ref) async {
  await ref.watch(openReportsProvider.future);
  return parseList(await ref.watch(apiProvider).get('/shortages/order-list'), OrderGroup.fromJson);
});

/// Ordered but not received yet, longest waiting first.
final onTheWayProvider = Provider.autoDispose<AsyncValue<List<ShortageReport>>>(
  (ref) => ref
      .watch(openReportsProvider)
      .whenData(
        (reports) =>
            reports.where((r) => r.status == ShortageStatus.ordered).toList()
              ..sort((a, b) => a.orderedAt!.compareTo(b.orderedAt!)),
      ),
);

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key, required this.branchName});
  final String branchName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() async {
      ref.invalidate(openReportsProvider);
      await ref.read(openReportsProvider.future);
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Siparişler'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Verilecek'),
              Tab(text: 'Yolda'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AsyncList(
              value: ref.watch(orderListProvider),
              onRefresh: refresh,
              builder: (groups) => groups.isEmpty
                  ? const EmptyList(
                      icon: Icons.task_alt,
                      text: 'Verilecek sipariş yok. Onayladığın ürünler burada toplanır.',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final group in groups)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _GroupCard(key: ValueKey(group.supplierId), group: group, branchName: branchName),
                          ),
                      ],
                    ),
            ),
            AsyncList(
              value: ref.watch(onTheWayProvider),
              onRefresh: refresh,
              builder: (reports) => reports.isEmpty
                  ? const EmptyList(icon: Icons.local_shipping, text: 'Teslim beklenen ürün yok.')
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final report in reports)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _OnTheWayCard(key: ValueKey(report.id), report: report),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends ConsumerStatefulWidget {
  const _GroupCard({super.key, required this.group, required this.branchName});
  final OrderGroup group;
  final String branchName;

  @override
  ConsumerState<_GroupCard> createState() => _GroupCardState();
}

class _GroupCardState extends ConsumerState<_GroupCard> {
  var _busy = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.group.message(widget.branchName)));
    if (mounted) showMessage(context, 'Sipariş metni kopyalandı.');
  }

  Future<void> _markOrdered() async {
    final items = widget.group.items;
    final sure = await confirm(
      context,
      title: 'Sipariş verildi mi?',
      text: '${items.length} ürün "Yolda" listesine geçecek. Bu geri alınamaz.',
      action: 'Evet, verildi',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final ok = await tryRun(
      context,
      () async => ref.read(apiProvider).post('/shortages/mark-ordered', {
        'ids': [for (final item in items) item.reportId],
      }),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) showMessage(context, '${items.length} ürün yolda.');
    ref.invalidate(openReportsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 12,
              children: [
                IconCircle(
                  icon: switch (group.supplierType) {
                    SupplierType.hq => Icons.business,
                    SupplierType.external => Icons.local_shipping,
                    null => Icons.help_outline,
                  },
                  color: theme.colorScheme.primary,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.supplierName ?? 'Tedarikçisi olmayanlar',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        group.supplierType?.label ?? 'Ürünler ekranından tedarikçi atayabilirsin.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            for (final item in group.items)
              Row(
                spacing: 8,
                children: [
                  Icon(item.level.icon, size: 18, color: item.level.foreground, semanticLabel: item.level.label),
                  Expanded(child: Text(item.productName, style: theme.textTheme.bodyLarge)),
                  Text(item.amount, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copy,
                    icon: const Icon(Icons.copy),
                    label: const Text('Kopyala'),
                  ),
                ),
                Expanded(
                  child: FilledButton(onPressed: _busy ? null : _markOrdered, child: const Text('Sipariş verildi')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OnTheWayCard extends ConsumerStatefulWidget {
  const _OnTheWayCard({super.key, required this.report});
  final ShortageReport report;

  @override
  ConsumerState<_OnTheWayCard> createState() => _OnTheWayCardState();
}

class _OnTheWayCardState extends ConsumerState<_OnTheWayCard> {
  var _busy = false;

  Future<void> _receive() async {
    final report = widget.report;
    setState(() => _busy = true);
    final ok = await tryRun(context, () async => ref.read(apiProvider).post('/shortages/${report.id}/receive'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) showMessage(context, '${report.productName} teslim alındı.');
    ref.invalidate(openReportsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(report.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          '${formatQuantity(report.approvedQty ?? report.requestedQty)} ${report.unit.label}'
          ' · Sipariş: ${dayAndTime(report.orderedAt!)}',
        ),
        trailing: FilledButton.tonal(onPressed: _busy ? null : _receive, child: const Text('Teslim alındı')),
      ),
    );
  }
}

/// Home screen card with what is left to order and to receive.
class OrdersCard extends ConsumerWidget {
  const OrdersCard({super.key, required this.branchName});
  final String branchName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openReportsProvider).value;
    int count(ShortageStatus status) => open?.where((r) => r.status == status).length ?? 0;
    final toOrder = count(ShortageStatus.approved);
    final onTheWay = count(ShortageStatus.ordered);
    return StatusCard(
      icon: Icons.shopping_cart,
      title: 'Siparişler',
      text: open == null
          ? 'Onaylanan ürünler'
          : toOrder + onTheWay == 0
          ? 'Bekleyen sipariş yok'
          : [if (toOrder > 0) '$toOrder ürün verilecek', if (onTheWay > 0) '$onTheWay ürün yolda'].join(' · '),
      waiting: toOrder > 0,
      onTap: () {
        ref.invalidate(openReportsProvider);
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => OrdersScreen(branchName: branchName)));
      },
    );
  }
}

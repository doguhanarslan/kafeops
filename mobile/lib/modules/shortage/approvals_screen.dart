import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/widgets.dart';
import 'quantity_field.dart';
import 'shortage.dart';

/// Reports waiting for the manager: products that ran out first, then the longest waiting.
final pendingReportsProvider = Provider.autoDispose<AsyncValue<List<ShortageReport>>>(
  (ref) => ref
      .watch(openReportsProvider)
      .whenData(
        (reports) => reports.where((r) => r.status == ShortageStatus.reported).toList()
          ..sort(
            (a, b) =>
                a.level == b.level ? a.reportedAt.compareTo(b.reportedAt) : b.level.index.compareTo(a.level.index),
          ),
      ),
);

class ApprovalsScreen extends ConsumerWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Onay bekleyenler')),
    body: AsyncList(
      value: ref.watch(pendingReportsProvider),
      onRefresh: () => ref.refresh(openReportsProvider.future),
      builder: (reports) => reports.isEmpty
          ? const EmptyList(icon: Icons.task_alt, text: 'Onay bekleyen bildirim yok.')
          // Not a lazy list, which would forget a changed quantity when its card scrolls away.
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                spacing: 12,
                children: [for (final report in reports) _ReportCard(key: ValueKey(report.id), report: report)],
              ),
            ),
    ),
  );
}

class _ReportCard extends ConsumerStatefulWidget {
  const _ReportCard({super.key, required this.report});
  final ShortageReport report;

  @override
  ConsumerState<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends ConsumerState<_ReportCard> {
  late final _quantity = TextEditingController(text: formatQuantity(widget.report.requestedQty));
  var _busy = false;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final report = widget.report;
    final quantity = parseQuantity(_quantity.text);
    if (quantity == null) {
      showMessage(context, 'Geçerli bir miktar yaz.');
      return;
    }
    await _act('approve', '${report.productName} onaylandı: ${formatQuantity(quantity)} ${report.unit.label}', {
      'quantity': quantity,
    });
  }

  Future<void> _reject() async {
    final report = widget.report;
    final sure = await confirm(
      context,
      title: 'Bildirim reddedilsin mi?',
      text: '${report.productName} sipariş listesine eklenmeyecek. Gerekirse yeniden bildirilebilir.',
      action: 'Reddet',
    );
    if (sure && mounted) await _act('reject', '${report.productName} reddedildi.');
  }

  Future<void> _act(String action, String message, [Object? body]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    final ok = await tryRun(
      context,
      () async => ref.read(apiProvider).post('/shortages/${widget.report.id}/$action', body),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) showMessage(context, message);
    ref.invalidate(openReportsProvider); // Also after a failure: another manager may have decided already.
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final level = report.level;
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
                IconCircle(icon: level.icon, color: level.foreground),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.productName,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        report.whoAndWhen,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                DecoratedBox(
                  decoration: ShapeDecoration(color: level.background, shape: const StadiumBorder()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Text(
                      level.label,
                      style: TextStyle(color: level.foreground, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
            if (report.note case final note?) Text('Not: $note'),
            QuantityField(label: 'Miktar', controller: _quantity, unit: report.unit),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: _busy ? null : _reject, child: const Text('Reddet')),
                ),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _approve,
                    icon: const Icon(Icons.check),
                    label: const Text('Onayla'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Home screen card with the number of waiting reports. Reloads whenever the app comes back to the front.
class ApprovalsCard extends ConsumerStatefulWidget {
  const ApprovalsCard({super.key});

  @override
  ConsumerState<ApprovalsCard> createState() => _ApprovalsCardState();
}

class _ApprovalsCardState extends ConsumerState<ApprovalsCard> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => ref.invalidate(openReportsProvider));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingReportsProvider).value;
    final outCount = pending?.where((r) => r.level == ShortageLevel.out).length ?? 0;
    final waiting = pending != null && pending.isNotEmpty;
    final colors = Theme.of(context).colorScheme;

    return Card(
      color: waiting ? ShortageLevel.low.background : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: IconCircle(
          icon: waiting ? Icons.pending_actions : Icons.task_alt,
          color: waiting ? ShortageLevel.low.foreground : colors.primary,
        ),
        title: const Text('Onay bekleyenler', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(switch (pending) {
          null => 'Eksik ürün bildirimleri',
          [] => 'Bekleyen bildirim yok',
          _ => '${pending.length} bildirim${outCount == 0 ? '' : ' · $outCount ürün bitti'}',
        }),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          ref.invalidate(openReportsProvider);
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ApprovalsScreen()));
        },
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/period.dart';
import '../../core/quantity_field.dart';

enum WasteReason {
  expired('Expired', 'Tarihi geçti', Icons.event_busy),
  spoiled('Spoiled', 'Bozuldu', Icons.sick),
  broken('Broken', 'Döküldü / kırıldı', Icons.broken_image),
  mistake('Mistake', 'Yanlış hazırlandı', Icons.error_outline),
  unsold('Unsold', 'Gün sonu kaldı', Icons.nightlight),
  other('Other', 'Diğer', Icons.more_horiz);

  const WasteReason(this.api, this.label, this.icon);
  final String api;
  final String label;
  final IconData icon;

  static WasteReason parse(String value) => values.firstWhere((r) => r.api == value);
}

class WasteEntry {
  WasteEntry.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      productId = json['productId'] as String,
      productName = json['productName'] as String,
      category = json['category'] as String,
      unit = Unit.parse(json['unit'] as String),
      quantity = (json['quantity'] as num).toDouble(),
      reason = WasteReason.parse(json['reason'] as String),
      note = json['note'] as String?,
      recordedBy = json['recordedBy'] as String,
      recordedAt = DateTime.parse(json['recordedAt'] as String).toLocal();

  final String id;
  final String productId;
  final String productName;
  final String category;
  final Unit unit;
  final double quantity;
  final WasteReason reason;
  final String? note;
  final String recordedBy;
  final DateTime recordedAt;
}

/// Total amount, separately for each unit: "5 adet · 2,5 L".
String totalAmount(Iterable<WasteEntry> entries) {
  final totals = <Unit, double>{};
  for (final entry in entries) {
    totals[entry.unit] = (totals[entry.unit] ?? 0) + entry.quantity;
  }
  // Rounded, because adding decimals gives results like 0.30000000000000004.
  return [
    for (final unit in Unit.values)
      if (totals[unit] case final total?) '${formatQuantity(double.parse(total.toStringAsFixed(2)))} ${unit.label}',
  ].join(' · ');
}

/// Newest first.
final wasteProvider = FutureProvider.autoDispose.family<List<WasteEntry>, Period>(
  (ref, period) async => parseList(
    await ref.watch(apiProvider).get('/waste?from=${isoDate(period.first)}&to=${isoDate(period.last)}'),
    WasteEntry.fromJson,
  ),
);

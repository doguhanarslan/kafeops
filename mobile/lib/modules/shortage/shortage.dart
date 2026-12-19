import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/catalog/catalog.dart';
import '../../core/models.dart';

enum ShortageLevel {
  low('Low', 'Azaldı', Icons.trending_down, Color(0xFFFFE7B8), Color(0xFF5C3A00)),
  out('Out', 'Bitti', Icons.block, Color(0xFFFFDAD6), Color(0xFF8C1010));

  const ShortageLevel(this.api, this.label, this.icon, this.background, this.foreground);
  final String api;
  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;

  static ShortageLevel parse(String value) => values.firstWhere((l) => l.api == value);
}

enum ShortageStatus {
  reported('Reported', 'Onay bekliyor'),
  approved('Approved', 'Onaylandı'),
  ordered('Ordered', 'Sipariş edildi'),
  received('Received', 'Teslim alındı'),
  rejected('Rejected', 'Reddedildi');

  const ShortageStatus(this.api, this.label);
  final String api;
  final String label;

  static ShortageStatus parse(String value) => values.firstWhere((s) => s.api == value);
}

class ShortageReport {
  ShortageReport.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      productId = json['productId'] as String,
      productName = json['productName'] as String,
      unit = Unit.parse(json['unit'] as String),
      requestedQty = (json['requestedQty'] as num).toDouble(),
      approvedQty = (json['approvedQty'] as num?)?.toDouble(),
      orderedAt = json['orderedAt'] == null ? null : DateTime.parse(json['orderedAt'] as String).toLocal(),
      note = json['note'] as String?,
      level = ShortageLevel.parse(json['level'] as String),
      status = ShortageStatus.parse(json['status'] as String),
      reportedBy = json['reportedBy'] as String,
      reportedAt = DateTime.parse(json['reportedAt'] as String).toLocal();

  final String id;
  final String productId;
  final String productName;
  final Unit unit;
  final double requestedQty;
  final double? approvedQty;
  final DateTime? orderedAt;
  final String? note;
  final ShortageLevel level;
  final ShortageStatus status;
  final String reportedBy;
  final DateTime reportedAt;

  /// For example "Ali Barista, bugün 14:05".
  String get whoAndWhen => '$reportedBy, ${dayAndTime(reportedAt)}';
}

/// For example "bugün 14:05" or "18.12 09:30".
String dayAndTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  final day = DateUtils.isSameDay(DateTime.now(), time) ? 'bugün' : '${two(time.day)}.${two(time.month)}';
  return '$day ${two(time.hour)}:${two(time.minute)}';
}

/// Everything not yet received or rejected.
final openReportsProvider = FutureProvider.autoDispose(
  (ref) async => parseList(await ref.watch(apiProvider).get('/shortages'), ShortageReport.fromJson),
);

/// What the report screen shows.
typedef ReportBoard = ({
  List<Product> products,

  /// Most reported first.
  List<Product> frequent,

  /// Open reports by product id; the server allows one per product.
  Map<String, ShortageReport> open,
});

final reportBoardProvider = FutureProvider.autoDispose<ReportBoard>((ref) async {
  final api = ref.watch(apiProvider);
  // Not a record's .wait, which would hide the ApiException inside another error.
  final [all, reports, frequentIds] = await Future.wait<dynamic>([
    ref.watch(productsProvider.future),
    ref.watch(openReportsProvider.future),
    api.get('/shortages/frequent'),
  ]);
  final products = {
    for (final product in all as List<Product>)
      if (product.isActive) product.id: product,
  };
  return (
    products: products.values.toList(),
    frequent: [for (final id in frequentIds as List) ?products[id]],
    open: {for (final report in reports as List<ShortageReport>) report.productId: report},
  );
});

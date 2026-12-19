import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/models.dart';

/// First and last day, both included.
typedef Period = ({DateTime first, DateTime last});

enum Span {
  day('Günlük', 'Bugün', 'Geçmiş gün'),
  week('Haftalık', 'Bu hafta', 'Geçmiş hafta'),
  month('Aylık', 'Bu ay', 'Geçmiş ay');

  const Span(this.label, this.current, this.past);
  final String label;
  final String current;
  final String past;

  /// Weeks start on Monday.
  Period periodOf(DateTime day) => switch (this) {
    Span.day => (first: day, last: day),
    Span.week => (
      first: DateUtils.addDaysToDate(day, 1 - day.weekday),
      last: DateUtils.addDaysToDate(day, 7 - day.weekday),
    ),
    Span.month => (first: DateTime(day.year, day.month), last: DateTime(day.year, day.month + 1, 0)),
  };
}

class Person {
  Person.fromJson(Map<String, dynamic> json)
    : membershipId = json['membershipId'] as String,
      fullName = json['fullName'] as String,
      role = Role.parse(json['role'] as String),
      employmentType = EmploymentType.parse(json['employmentType'] as String);

  final String membershipId;
  final String fullName;
  final Role role;
  final EmploymentType employmentType;
}

typedef DayEntry = ({Person person, bool worked});
typedef PeriodEntry = ({Person person, Set<DateTime> days});

/// The date as the server writes it: 2026-03-02.
String isoDate(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

final dayProvider = FutureProvider.autoDispose.family<List<DayEntry>, DateTime>(
  (ref, day) async => parseList(
    await ref.watch(apiProvider).get('/attendance/${isoDate(day)}'),
    (json) => (person: Person.fromJson(json), worked: json['worked'] as bool),
  ),
);

final periodProvider = FutureProvider.autoDispose.family<List<PeriodEntry>, Period>(
  (ref, period) async => parseList(
    await ref.watch(apiProvider).get('/attendance?from=${isoDate(period.first)}&to=${isoDate(period.last)}'),
    (json) =>
        (person: Person.fromJson(json), days: {for (final day in json['days'] as List) DateTime.parse(day as String)}),
  ),
);

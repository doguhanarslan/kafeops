import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/period.dart';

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

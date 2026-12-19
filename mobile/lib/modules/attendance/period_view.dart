import 'package:material_ui/material_ui.dart';

import '../../core/period.dart';
import '../../core/widgets.dart';
import 'attendance.dart';
import 'day_view.dart';

/// A week or month: how many days each person worked, and which ones.
class PeriodView extends StatelessWidget {
  const PeriodView({super.key, required this.people, required this.period, required this.span, required this.onDayTap});
  final List<PeriodEntry> people;
  final Period period;
  final Span span;
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return noTeam;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        for (final entry in people) Padding(padding: const EdgeInsets.only(bottom: 8), child: _card(context, entry)),
      ],
    );
  }

  Widget _card(BuildContext context, PeriodEntry entry) {
    final (:person, :days) = entry;
    final theme = Theme.of(context);
    final name = Text(person.fullName);
    final details = Text('${person.role.label} · ${person.employmentType.label}');
    final total = Text(
      '${days.length} gün',
      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.primary),
    );
    final calendar = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: _Days(days: days, period: period, onDayTap: onDayTap),
    );

    return Card(
      // A month of days for everyone would be a long page, so it opens per person.
      child: span == Span.month
          ? ExpansionTile(
              key: PageStorageKey('${person.membershipId} ${period.first}'),
              shape: const Border(),
              leading: Avatar(person.fullName),
              title: name,
              subtitle: details,
              trailing: total,
              children: [calendar],
            )
          : Column(
              children: [
                ListTile(leading: Avatar(person.fullName), title: name, subtitle: details, trailing: total),
                calendar,
              ],
            ),
    );
  }
}

/// Calendar from Monday to Sunday with the worked days filled in. A tap opens the day.
class _Days extends StatelessWidget {
  const _Days({required this.days, required this.period, required this.onDayTap});
  final Set<DateTime> days;
  final Period period;
  final ValueChanged<DateTime> onDayTap;

  static const _weekdays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  @override
  Widget build(BuildContext context) {
    final blanks = period.first.weekday - 1;
    final count = blanks + period.last.day - period.first.day + 1;
    // A week can run into the next month, so its length does not follow from the day numbers.
    final cells = period.last.month == period.first.month ? count : 7;
    return Table(
      children: [
        TableRow(
          children: [
            for (final weekday in _weekdays)
              Text(weekday, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        for (var row = 0; row * 7 < cells; row++)
          TableRow(
            children: [
              for (var cell = row * 7; cell < row * 7 + 7; cell++)
                cell < blanks || cell >= cells
                    ? const SizedBox.shrink()
                    : _day(context, DateUtils.addDaysToDate(period.first, cell - blanks)),
            ],
          ),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime day) {
    final colors = Theme.of(context).colorScheme;
    final worked = days.contains(day);
    final isFuture = day.isAfter(DateTime.now());
    return Semantics(
      label: worked ? 'Çalıştı' : 'Çalışmadı',
      child: InkResponse(
        onTap: isFuture ? null : () => onDayTap(day),
        child: Container(
          height: 40,
          margin: const EdgeInsets.all(3),
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: worked ? colors.primary : null),
          child: Text(
            '${day.day}',
            style: TextStyle(
              fontWeight: worked ? FontWeight.w700 : null,
              color: worked ? colors.onPrimary : (isFuture ? colors.outlineVariant : colors.onSurfaceVariant),
            ),
          ),
        ),
      ),
    );
  }
}

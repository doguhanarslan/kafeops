import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import 'attendance.dart';
import 'day_view.dart';
import 'period_view.dart';

/// Who worked: one day, where the manager marks people, or a week or month at a glance.
class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key, required this.canEdit});
  final bool canEdit;

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  var _span = Span.day;

  /// Any day inside the period that is shown.
  var _day = _today;

  static DateTime get _today => DateUtils.dateOnly(DateTime.now());

  void _show(DateTime day, [Span? span]) => setState(() {
    _day = day.isAfter(_today) ? _today : DateUtils.dateOnly(day);
    _span = span ?? _span;
  });

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (day != null && mounted) _show(day);
  }

  @override
  Widget build(BuildContext context) {
    final period = _span.periodOf(_day);
    final isCurrent = !period.last.isBefore(_today);
    final theme = Theme.of(context);
    final dates = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Kim çalıştı?')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<Span>(
                showSelectedIcon: false,
                segments: [for (final span in Span.values) ButtonSegment(value: span, label: Text(span.label))],
                selected: {_span},
                onSelectionChanged: (selected) => setState(() => _span = selected.single),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Card(
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Önceki',
                    onPressed: () => _show(DateUtils.addDaysToDate(period.first, -1)),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _pickDay,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          children: [
                            Text(isCurrent ? _span.current : _span.past, style: theme.textTheme.titleSmall),
                            Text(
                              switch (_span) {
                                Span.day => dates.formatFullDate(_day),
                                Span.week =>
                                  '${dates.formatShortMonthDay(period.first)} – ${dates.formatShortMonthDay(period.last)}',
                                Span.month => dates.formatMonthYear(_day),
                              },
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sonraki',
                    onPressed: isCurrent ? null : () => _show(DateUtils.addDaysToDate(period.last, 1)),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _span == Span.day
                ? DayView(day: _day, canEdit: widget.canEdit)
                : AsyncList(
                    value: ref.watch(periodProvider(period)),
                    onRefresh: () => ref.refresh(periodProvider(period).future),
                    builder: (people) => PeriodView(
                      people: people,
                      period: period,
                      span: _span,
                      onDayTap: (day) => _show(day, Span.day),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

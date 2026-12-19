import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/period.dart';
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
  var _day = DateUtils.dateOnly(DateTime.now());

  void _show(Span span, DateTime day) => setState(() {
    _span = span;
    _day = day;
  });

  @override
  Widget build(BuildContext context) {
    final period = _span.periodOf(_day);
    return Scaffold(
      appBar: AppBar(title: const Text('Kim çalıştı?')),
      body: Column(
        children: [
          PeriodPicker(span: _span, day: _day, onChanged: _show),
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
                      onDayTap: (day) => _show(Span.day, day),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

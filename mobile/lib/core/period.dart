import 'package:material_ui/material_ui.dart';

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

/// The date as the server writes it: 2026-03-02.
String isoDate(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// For example "bugün 14:05" or "18.12 09:30".
String dayAndTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  final day = DateUtils.isSameDay(DateTime.now(), time) ? 'bugün' : '${two(time.day)}.${two(time.month)}';
  return '$day ${two(time.hour)}:${two(time.minute)}';
}

/// Picks a day, week or month up to today.
class PeriodPicker extends StatelessWidget {
  const PeriodPicker({super.key, required this.span, required this.day, required this.onChanged});
  final Span span;

  /// Any day inside the period that is shown.
  final DateTime day;
  final void Function(Span span, DateTime day) onChanged;

  static DateTime get _today => DateUtils.dateOnly(DateTime.now());

  void _show(DateTime day) => onChanged(span, day.isAfter(_today) ? _today : DateUtils.dateOnly(day));

  Future<void> _pickDay(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && context.mounted) _show(picked);
  }

  @override
  Widget build(BuildContext context) {
    final period = span.periodOf(day);
    final isCurrent = !period.last.isBefore(_today);
    final theme = Theme.of(context);
    final dates = MaterialLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          SegmentedButton<Span>(
            showSelectedIcon: false,
            segments: [for (final span in Span.values) ButtonSegment(value: span, label: Text(span.label))],
            selected: {span},
            onSelectionChanged: (selected) => onChanged(selected.single, day),
          ),
          Card(
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Önceki',
                  onPressed: () => _show(DateUtils.addDaysToDate(period.first, -1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDay(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          Text(isCurrent ? span.current : span.past, style: theme.textTheme.titleSmall),
                          Text(
                            switch (span) {
                              Span.day => dates.formatFullDate(day),
                              Span.week =>
                                '${dates.formatShortMonthDay(period.first)} – ${dates.formatShortMonthDay(period.last)}',
                              Span.month => dates.formatMonthYear(day),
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
        ],
      ),
    );
  }
}

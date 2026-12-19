import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

class Attendance {
  Attendance.fromJson(Map<String, dynamic> json)
    : membershipId = json['membershipId'] as String,
      fullName = json['fullName'] as String,
      role = Role.parse(json['role'] as String),
      employmentType = EmploymentType.parse(json['employmentType'] as String),
      worked = json['worked'] as bool;

  final String membershipId;
  final String fullName;
  final Role role;
  final EmploymentType employmentType;
  final bool worked;
}

String _path(DateTime day) =>
    '/attendance/${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

final attendanceProvider = FutureProvider.autoDispose.family<List<Attendance>, DateTime>(
  (ref, day) async => parseList(await ref.watch(apiProvider).get(_path(day)), Attendance.fromJson),
);

/// Who worked on a day. Each tap is saved at once.
class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key, required this.canEdit});
  final bool canEdit;

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  var _day = DateUtils.dateOnly(DateTime.now());
  var _saving = false;

  void _show(DateTime day) => setState(() => _day = DateUtils.dateOnly(day));

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (day != null && mounted) _show(day);
  }

  Future<void> _toggle(Attendance person) async {
    final day = _day;
    final path = '${_path(day)}/${person.membershipId}';
    setState(() => _saving = true);
    await tryRun(context, () async {
      final api = ref.read(apiProvider);
      await (person.worked ? api.delete(path) : api.put(path));
      ref.invalidate(attendanceProvider(day));
      await ref.read(attendanceProvider(day).future);
    });
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final isToday = !_day.isBefore(DateUtils.dateOnly(DateTime.now()));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Kim çalıştı?')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Card(
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Önceki gün',
                    onPressed: () => _show(DateUtils.addDaysToDate(_day, -1)),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _pickDay,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          children: [
                            Text(isToday ? 'Bugün' : 'Geçmiş gün', style: theme.textTheme.titleSmall),
                            Text(
                              MaterialLocalizations.of(context).formatFullDate(_day),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sonraki gün',
                    onPressed: isToday ? null : () => _show(DateUtils.addDaysToDate(_day, 1)),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: AsyncList(
              value: ref.watch(attendanceProvider(_day)),
              onRefresh: () => ref.refresh(attendanceProvider(_day).future),
              builder: _list,
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<Attendance> people) {
    if (people.isEmpty) {
      return const EmptyList(icon: Icons.group_add, text: 'Henüz ekip yok. Katılım kodunu paylaşıp ekibini davet et.');
    }
    final count = people.where((p) => p.worked).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            count == 0 && widget.canEdit ? 'Çalışanlara dokunarak işaretle.' : '$count kişi çalıştı',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final person in people) Padding(padding: const EdgeInsets.only(bottom: 8), child: _person(person)),
      ],
    );
  }

  Widget _person(Attendance person) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: person.worked ? colors.primaryContainer : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Avatar(person.fullName),
        title: Text(person.fullName),
        subtitle: Text('${person.role.label} · ${person.employmentType.label}'),
        trailing: Icon(
          person.worked ? Icons.check_circle : Icons.circle_outlined,
          size: 32,
          color: person.worked ? colors.primary : colors.outline,
          semanticLabel: person.worked ? 'Çalıştı' : 'Çalışmadı',
        ),
        onTap: widget.canEdit && !_saving ? () => _toggle(person) : null,
      ),
    );
  }
}

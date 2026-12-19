import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/period.dart';
import '../../core/widgets.dart';
import 'attendance.dart';

const noTeam = EmptyList(icon: Icons.group_add, text: 'Henüz ekip yok. Katılım kodunu paylaşıp ekibini davet et.');

/// One day; a tap marks or unmarks a person and is saved at once.
class DayView extends ConsumerStatefulWidget {
  const DayView({super.key, required this.day, required this.canEdit});
  final DateTime day;
  final bool canEdit;

  @override
  ConsumerState<DayView> createState() => _DayViewState();
}

class _DayViewState extends ConsumerState<DayView> {
  var _saving = false;

  Future<void> _toggle(DayEntry entry) async {
    final day = widget.day;
    final path = '/attendance/${isoDate(day)}/${entry.person.membershipId}';
    setState(() => _saving = true);
    await tryRun(context, () async {
      final api = ref.read(apiProvider);
      await (entry.worked ? api.delete(path) : api.put(path));
      ref.invalidate(dayProvider(day));
      await ref.read(dayProvider(day).future);
    });
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => AsyncList(
    value: ref.watch(dayProvider(widget.day)),
    onRefresh: () => ref.refresh(dayProvider(widget.day).future),
    builder: _list,
  );

  Widget _list(List<DayEntry> entries) {
    if (entries.isEmpty) return noTeam;
    final count = entries.where((e) => e.worked).length;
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
        for (final entry in entries) Padding(padding: const EdgeInsets.only(bottom: 8), child: _card(entry)),
      ],
    );
  }

  Widget _card(DayEntry entry) {
    final (:person, :worked) = entry;
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: worked ? colors.primaryContainer : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Avatar(person.fullName),
        title: Text(person.fullName),
        subtitle: Text('${person.role.label} · ${person.employmentType.label}'),
        trailing: Icon(
          worked ? Icons.check_circle : Icons.circle_outlined,
          size: 32,
          color: worked ? colors.primary : colors.outline,
          semanticLabel: worked ? 'Çalıştı' : 'Çalışmadı',
        ),
        onTap: widget.canEdit && !_saving ? () => _toggle(entry) : null,
      ),
    );
  }
}

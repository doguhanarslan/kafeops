import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';

final staffProvider = FutureProvider.autoDispose(
  (ref) async => parseList(await ref.watch(apiProvider).get('/staff'), StaffMember.fromJson),
);

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key, required this.myRole});
  final Role myRole;

  /// Managers decide on staff, owners decide on managers.
  bool _canManage(StaffMember member) => member.role == (myRole == Role.owner ? Role.manager : Role.staff);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> act(StaffMember member, String action, String message) async {
      final ok = await tryRun(context, () async => ref.read(apiProvider).post('/staff/${member.id}/$action'));
      ref.invalidate(staffProvider); // Also after a failure: someone else may have decided already.
      if (ok && context.mounted) showMessage(context, message);
    }

    Future<void> remove(StaffMember member) async {
      final sure = await confirm(
        context,
        title: 'Şubeden çıkarılsın mı?',
        text: '${member.fullName} bu şubeye erişimini hemen kaybedecek.',
        action: 'Çıkar',
      );
      if (sure && context.mounted) await act(member, 'remove', '${member.fullName} şubeden çıkarıldı.');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Personel')),
      body: AsyncList(
        value: ref.watch(staffProvider),
        onRefresh: () => ref.refresh(staffProvider.future),
        builder: (members) {
          final pending = members.where((m) => !m.isActive);
          return ListView(
            children: [
              if (pending.isNotEmpty) const _Header('Onay bekleyenler'),
              for (final member in pending)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      ListTile(title: Text(member.fullName), subtitle: Text('${member.role.label} · ${member.email}')),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: _canManage(member)
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => act(member, 'reject', '${member.fullName} reddedildi.'),
                                    child: const Text('Reddet'),
                                  ),
                                  FilledButton(
                                    onPressed: () => act(member, 'approve', '${member.fullName} onaylandı.'),
                                    child: const Text('Onayla'),
                                  ),
                                ],
                              )
                            : Text(
                                member.role == Role.manager ? 'İşletme sahibi onaylamalı.' : 'Müdür onaylamalı.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                      ),
                    ],
                  ),
                ),
              const _Header('Ekip'),
              for (final member in members.where((m) => m.isActive))
                ListTile(
                  title: Text(member.fullName),
                  subtitle: Text('${member.role.label} · ${member.email}'),
                  trailing: _canManage(member)
                      ? IconButton(
                          tooltip: 'Şubeden çıkar',
                          icon: const Icon(Icons.person_remove),
                          onPressed: () => remove(member),
                        )
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

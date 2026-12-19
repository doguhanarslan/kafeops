import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../session.dart';
import '../widgets.dart';

class LogOutButton extends ConsumerWidget {
  const LogOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: 'Çıkış yap',
    icon: const Icon(Icons.logout),
    onPressed: () async {
      final sure = await confirm(
        context,
        title: 'Çıkış yapılsın mı?',
        text: 'Tekrar girmek için e-posta ve şifren gerekecek.',
        action: 'Çıkış yap',
      );
      if (sure && context.mounted) await ref.read(sessionProvider.notifier).logOut();
    },
  );
}

/// Shown to users who do not belong to any branch yet.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Hoş geldin',
    actions: const [LogOutButton()],
    children: [
      const Text('Nasıl başlamak istiyorsun?'),
      _Choice(
        icon: Icons.group_add,
        title: 'Şubeye katıl',
        text: 'Müdüründen veya işletme sahibinden aldığın kodla katıl.',
        screen: const JoinScreen(),
      ),
      _Choice(
        icon: Icons.storefront,
        title: 'Şube kur',
        text: 'İşletme sahibiysen şubeni oluştur ve ekibini davet et.',
        screen: const CreateBranchScreen(),
      ),
    ],
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.title, required this.text, required this.screen});
  final IconData icon;
  final String title;
  final String text;
  final Widget screen;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: IconCircle(icon: icon, color: Theme.of(context).colorScheme.primary),
      trailing: const Icon(Icons.chevron_right),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(text),
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen)),
    ),
  );
}

class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key});

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _code = TextEditingController();
  var _role = Role.staff;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Şubeye katıl',
    children: [
      TextFormField(
        controller: _code,
        decoration: const InputDecoration(labelText: 'Katılım kodu', helperText: '8 karakter'),
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        validator: notEmpty,
      ),
      const Text('Görevin'),
      SegmentedButton<Role>(
        segments: [
          for (final role in [Role.staff, Role.manager]) ButtonSegment(value: role, label: Text(role.label)),
        ],
        selected: {_role},
        onSelectionChanged: (selected) => setState(() => _role = selected.single),
      ),
      Text(_role == Role.staff ? 'İsteğini müdür onaylayacak.' : 'İsteğini işletme sahibi onaylayacak.'),
      SubmitButton(
        label: 'Katılma isteği gönder',
        onSubmit: () => ref.read(sessionProvider.notifier).join(_code.text, _role),
      ),
    ],
  );
}

class CreateBranchScreen extends ConsumerStatefulWidget {
  const CreateBranchScreen({super.key});

  @override
  ConsumerState<CreateBranchScreen> createState() => _CreateBranchScreenState();
}

class _CreateBranchScreenState extends ConsumerState<CreateBranchScreen> {
  final _organization = TextEditingController();
  final _branch = TextEditingController();

  @override
  void dispose() {
    _organization.dispose();
    _branch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Şube kur',
    children: [
      TextFormField(
        controller: _organization,
        decoration: const InputDecoration(labelText: 'İşletme adı'),
        textCapitalization: TextCapitalization.words,
        maxLength: 100,
        validator: notEmpty,
      ),
      TextFormField(
        controller: _branch,
        decoration: const InputDecoration(labelText: 'Şube adı', hintText: 'Örneğin: Antares'),
        textCapitalization: TextCapitalization.words,
        maxLength: 100,
        validator: notEmpty,
      ),
      const Text('Standart kafe ürün listesi şubene otomatik eklenecek. Sonra istediğin gibi düzenleyebilirsin.'),
      SubmitButton(
        label: 'Şubeyi oluştur',
        onSubmit: () =>
            ref.read(sessionProvider.notifier).createOrganization(_organization.text.trim(), _branch.text.trim()),
      ),
    ],
  );
}

class PendingScreen extends ConsumerWidget {
  const PendingScreen({super.key, required this.membership});
  final Membership membership;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FormPage(
    title: 'Onay bekleniyor',
    actions: const [LogOutButton()],
    children: [
      const SizedBox(height: 32),
      const Icon(Icons.hourglass_top, size: 64),
      Text(
        '${membership.branchName} şubesine ${membership.role.label.toLowerCase()} olarak katılma isteğin gönderildi.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Text(
        membership.role == Role.manager
            ? 'İşletme sahibi onaylayınca uygulamayı kullanabilirsin.'
            : 'Müdür onaylayınca uygulamayı kullanabilirsin.',
        textAlign: TextAlign.center,
      ),
      SubmitButton(
        label: 'Durumu kontrol et',
        onSubmit: () async {
          await ref.read(sessionProvider.notifier).reload();
          if (context.mounted) showMessage(context, 'İsteğin hâlâ onay bekliyor.');
        },
      ),
    ],
  );
}

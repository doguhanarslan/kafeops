import 'package:material_ui/material_ui.dart';

import 'core/auth/onboarding_screens.dart';
import 'core/catalog/products_screen.dart';
import 'core/catalog/suppliers_screen.dart';
import 'core/models.dart';
import 'core/staff/join_code_screen.dart';
import 'core/staff/staff_screen.dart';
import 'modules/shortage/report_screen.dart';

/// Outside core because it brings core and the modules together.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.membership});
  final Membership membership;

  @override
  Widget build(BuildContext context) => membership.role == Role.staff
      ? ReportScreen(title: membership.branchName, actions: const [LogOutButton()])
      : Scaffold(
          appBar: AppBar(title: Text(membership.branchName), actions: const [LogOutButton()]),
          body: ListView(
            children: [
              if (membership.role == Role.manager)
                const _Item(
                  icon: Icons.add_alert,
                  title: 'Eksik ürün bildir',
                  screen: ReportScreen(title: 'Eksik ürün bildir'),
                ),
              const _Item(icon: Icons.inventory_2, title: 'Ürünler', screen: ProductsScreen()),
              const _Item(icon: Icons.local_shipping, title: 'Tedarikçiler', screen: SuppliersScreen()),
              _Item(
                icon: Icons.group,
                title: 'Personel',
                screen: StaffScreen(myRole: membership.role),
              ),
              const _Item(icon: Icons.key, title: 'Katılım kodu', screen: JoinCodeScreen()),
            ],
          ),
        );
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.title, required this.screen});
  final IconData icon;
  final String title;
  final Widget screen;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen)),
  );
}

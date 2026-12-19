import 'package:material_ui/material_ui.dart';

import 'auth/onboarding_screens.dart';
import 'catalog/products_screen.dart';
import 'catalog/suppliers_screen.dart';
import 'models.dart';
import 'staff/join_code_screen.dart';
import 'staff/staff_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.membership});
  final Membership membership;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(membership.branchName), actions: const [LogOutButton()]),
    body: membership.role == Role.staff
        ? const Center(child: Text('Eksik ürün bildirimi yakında burada.'))
        : ListView(
            children: [
              _Item(icon: Icons.inventory_2, title: 'Ürünler', screen: const ProductsScreen()),
              _Item(icon: Icons.local_shipping, title: 'Tedarikçiler', screen: const SuppliersScreen()),
              _Item(
                icon: Icons.group,
                title: 'Personel',
                screen: StaffScreen(myRole: membership.role),
              ),
              _Item(icon: Icons.key, title: 'Katılım kodu', screen: const JoinCodeScreen()),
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

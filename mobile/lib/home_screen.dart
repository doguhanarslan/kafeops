import 'package:material_ui/material_ui.dart';

import 'core/auth/onboarding_screens.dart';
import 'core/catalog/products_screen.dart';
import 'core/catalog/suppliers_screen.dart';
import 'core/coffee.dart';
import 'core/models.dart';
import 'core/staff/join_code_screen.dart';
import 'core/staff/staff_screen.dart';
import 'core/widgets.dart';
import 'modules/attendance/attendance_screen.dart';
import 'modules/shortage/approvals_screen.dart';
import 'modules/shortage/orders_screen.dart';
import 'modules/shortage/report_screen.dart';
import 'modules/waste/record_waste_screen.dart';
import 'modules/waste/waste_screen.dart';

/// Outside core because it brings core and the modules together.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.membership});
  final Membership membership;

  @override
  Widget build(BuildContext context) {
    final role = membership.role;
    if (role == Role.staff) {
      return ReportScreen(
        appBar: homeBar(context, title: _BranchTitle(membership), actions: const [LogOutButton()]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _open(context, const RecordWasteScreen()),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Zayi ekle'),
        ),
      );
    }

    return Scaffold(
      appBar: homeBar(context, title: _BranchTitle(membership), actions: const [LogOutButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (role == Role.manager) ...[
            const Appear(child: _ReportCard()),
            const SizedBox(height: 12),
            const Appear(index: 1, child: ApprovalsCard()),
            const SizedBox(height: 12),
            Appear(index: 2, child: OrdersCard(branchName: membership.branchName)),
            const SizedBox(height: 12),
          ],
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 260,
              mainAxisExtent: 84 + MediaQuery.textScalerOf(context).scale(64),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            children: [
              for (final (index, item) in [
                _Item(
                  icon: Icons.event_available,
                  color: const Color(0xFF1769AA),
                  title: 'Kim çalıştı?',
                  text: 'Gün, hafta, ay',
                  screen: AttendanceScreen(canEdit: role == Role.manager),
                ),
                _Item(
                  icon: Icons.delete_outline,
                  color: const Color(0xFFB3261E),
                  title: 'Zayi',
                  text: 'Ne kadar, neden?',
                  screen: WasteScreen(canEdit: role == Role.manager),
                ),
                _Item(
                  icon: Icons.group,
                  color: const Color(0xFF6750A4),
                  title: 'Personel',
                  text: 'Onayla, ekibi yönet',
                  screen: StaffScreen(myRole: role),
                ),
                const _Item(
                  icon: Icons.coffee,
                  color: Color(0xFF6F4E37),
                  title: 'Ürünler',
                  text: 'Ürün listesini düzenle',
                  screen: ProductsScreen(),
                ),
                const _Item(
                  icon: Icons.local_shipping,
                  color: Color(0xFFB4541A),
                  title: 'Tedarikçiler',
                  text: 'Kimden alıyorsun?',
                  screen: SuppliersScreen(),
                ),
                const _Item(
                  icon: Icons.key,
                  color: Color(0xFF8A6D00),
                  title: 'Katılım kodu',
                  text: 'Ekibini davet et',
                  screen: JoinCodeScreen(),
                ),
              ].indexed)
                Appear(index: index + 3, child: item),
            ],
          ),
        ],
      ),
    );
  }
}

/// The café's name with the branch in small letters next to it, or below it when both do not fit on one line.
class _BranchTitle extends StatelessWidget {
  const _BranchTitle(this.membership);
  final Membership membership;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: membership.organizationName,
        children: [
          TextSpan(
            text: '  ${membership.branchName}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: DefaultTextStyle.of(context).style.color?.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

void _open(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

class _ReportCard extends StatelessWidget {
  const _ReportCard();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.primary,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        iconColor: colors.onPrimary,
        textColor: colors.onPrimary,
        leading: const Icon(Icons.add_alert, size: 32),
        title: const Text('Eksik ürün bildir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        subtitle: const Text('Azalan veya biten ürünü seç'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(context, ReportScreen(appBar: AppBar(title: const Text('Eksik ürün bildir')))),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.color, required this.title, required this.text, required this.screen});
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressCard(
      onTap: () => _open(context, screen),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconCircle(icon: icon, color: color),
            const Spacer(),
            Text(title, maxLines: 1, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

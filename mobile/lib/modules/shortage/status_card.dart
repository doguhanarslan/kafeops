import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import 'shortage.dart';

/// Wide home screen card that turns yellow while something is waiting for the manager.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.waiting,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String text;
  final bool waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: waiting ? ShortageLevel.low.background : null,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: IconCircle(
        icon: icon,
        color: waiting ? ShortageLevel.low.foreground : Theme.of(context).colorScheme.primary,
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(text),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

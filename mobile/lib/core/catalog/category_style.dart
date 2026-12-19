import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

typedef CategoryStyle = ({IconData icon, Color color});

/// Branches name their own categories, so the icon is guessed from words in the name.
CategoryStyle categoryStyle(String category) {
  final key = searchKey(category);
  for (final (words, style) in _styles) {
    if (words.any(key.contains)) return style;
  }
  return (icon: Icons.inventory_2, color: const Color(0xFF6B7280));
}

const _styles = <(List<String>, CategoryStyle)>[
  (['ambalaj', 'sarf', 'bardak'], (icon: Icons.takeout_dining, color: Color(0xFF8D6E4F))),
  (['surup', 'aroma'], (icon: Icons.water_drop, color: Color(0xFFB0457B))),
  (['sos', 'krema'], (icon: Icons.icecream, color: Color(0xFFB4541A))),
  (['toz', 'seker', 'tatlandirici'], (icon: Icons.grain, color: Color(0xFF8A6D00))),
  (['kahve', 'cay'], (icon: Icons.coffee, color: Color(0xFF6F4E37))),
  (['icecek', 'sut'], (icon: Icons.local_drink, color: Color(0xFF1769AA))),
  (['tatli', 'pasta', 'kek'], (icon: Icons.cake, color: Color(0xFFC2416B))),
  (['yiyecek', 'tuzlu', 'sandvic'], (icon: Icons.lunch_dining, color: Color(0xFF3F7D20))),
  (['temizlik'], (icon: Icons.cleaning_services, color: Color(0xFF00838F))),
  (['ozel'], (icon: Icons.auto_awesome, color: Color(0xFF6750A4))),
];

/// Category icon on a soft circle of its colour.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key});
  final String category;

  @override
  Widget build(BuildContext context) {
    final style = categoryStyle(category);
    return IconCircle(icon: style.icon, color: style.color);
  }
}

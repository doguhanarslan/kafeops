import 'package:material_ui/material_ui.dart';

import 'models.dart';

/// Null when the text is not an amount the server accepts. Takes a decimal comma as well.
double? parseQuantity(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || value < 0.01 || value > 99999 ? null : value;
}

String formatQuantity(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString().replaceAll('.', ',');

/// Amount with minus and plus buttons; it can also be typed.
class QuantityField extends StatelessWidget {
  const QuantityField({super.key, required this.label, required this.controller, required this.unit});
  final String label;
  final TextEditingController controller;
  final Unit unit;

  void _step(int change) {
    final value = parseQuantity(formatQuantity((parseQuantity(controller.text) ?? 0) + change));
    if (value != null) controller.text = formatQuantity(value);
  }

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(child: Text(label)),
      IconButton.filledTonal(tooltip: 'Azalt', onPressed: () => _step(-1), icon: const Icon(Icons.remove)),
      SizedBox(
        width: 72,
        child: TextField(
          controller: controller,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ),
      IconButton.filledTonal(tooltip: 'Artır', onPressed: () => _step(1), icon: const Icon(Icons.add)),
      Text(unit.label),
    ],
  );
}

class UnitChips extends StatelessWidget {
  const UnitChips({super.key, required this.selected, required this.onSelected});
  final Unit selected;
  final ValueChanged<Unit> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final unit in Unit.values)
        ChoiceChip(label: Text(unit.label), selected: unit == selected, onSelected: (_) => onSelected(unit)),
    ],
  );
}

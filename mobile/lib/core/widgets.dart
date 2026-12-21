import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'coffee.dart';

String errorText(Object error) => switch (error is ApiException ? error.code : '') {
  'network' => 'Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.',
  'session_expired' => 'Oturumun sona erdi. Tekrar giriş yap.',
  'invalid_credentials' => 'E-posta veya şifre hatalı.',
  'email_taken' => 'Bu e-posta ile bir hesap zaten var.',
  'invalid_join_code' => 'Katılım kodu geçersiz. Müdüründen yeni kodu iste.',
  'already_member' => 'Bu şubeye zaten katıldın veya isteğin onay bekliyor.',
  'no_branch_access' => 'Bu şubeye erişimin yok.',
  'role_not_allowed' => 'Bu işlem için yetkin yok.',
  'status_changed' => 'Bu kayıt başkası tarafından değiştirilmiş. Listeyi yenile.',
  'name_taken' => 'Bu isimde bir kayıt zaten var.',
  'invalid_phone' => 'Telefon numarası geçersiz. Örnek: 0532 123 45 67',
  'supplier_not_found' => 'Tedarikçi bulunamadı, silinmiş olabilir.',
  'product_not_found' => 'Ürün bulunamadı.',
  'already_reported' => 'Bu ürün zaten bildirildi.',
  'report_not_found' => 'Bildirim bulunamadı.',
  'member_not_found' => 'Kişi bulunamadı.',
  'waste_not_found' => 'Kayıt bulunamadı, silinmiş olabilir.',
  'future_date' => 'Gelecek bir gün işaretlenemez.',
  'invalid_input' => 'Bilgileri kontrol edip tekrar dene.',
  _ => 'Bir sorun oluştu. Tekrar dene.',
};

void showMessage(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Runs [action] and shows its error, if any. True when it succeeded.
Future<bool> tryRun(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, errorText(e));
    return false;
  }
}

/// Full-width button that validates the surrounding [Form], blocks double taps and shows errors.
class SubmitButton extends StatefulWidget {
  const SubmitButton({super.key, required this.label, required this.onSubmit});
  final String label;
  final Future<void> Function() onSubmit;

  @override
  State<SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<SubmitButton> {
  var _busy = false;

  Future<void> _submit() async {
    if (!(Form.maybeOf(context)?.validate() ?? true)) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    await tryRun(context, widget.onSubmit);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: _busy ? null : _submit,
    child: _busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(widget.label),
  );
}

/// Scrollable form page with evenly spaced fields.
class FormPage extends StatelessWidget {
  const FormPage({super.key, this.title, this.actions, this.decorated = false, required this.children});
  final String? title;
  final List<Widget>? actions;

  /// Beans in the corner, and the fields come in one by one. For the login and sign-up screens.
  final bool decorated;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: title == null && actions == null ? null : AppBar(title: Text(title ?? ''), actions: actions),
    body: Stack(
      children: [
        if (decorated)
          Positioned(
            top: 0,
            right: 0,
            width: 240,
            height: 300,
            child: BeanPattern(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.07),
              cut: Theme.of(context).colorScheme.surface,
            ),
          ),
        SafeArea(
          child: Form(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final (index, child) in children.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: decorated ? Appear(index: index, child: child) : child,
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Loading, error and pull-to-refresh handling for a list that comes from the server.
class AsyncList<T> extends StatelessWidget {
  const AsyncList({super.key, required this.value, required this.onRefresh, required this.builder});
  final AsyncValue<T> value;
  final Future<void> Function() onRefresh;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => value.when(
    skipLoadingOnReload: true,
    loading: () => const Center(child: BeanSpinner()),
    error: (error, _) => ErrorRetry(error: error, onRetry: onRefresh),
    data: (data) => RefreshIndicator(onRefresh: () => tryRun(context, onRefresh), child: builder(data)),
  );
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final void Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(errorText(error), textAlign: TextAlign.center),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Tekrar dene')),
        ],
      ),
    ),
  );
}

class IconCircle extends StatelessWidget {
  const IconCircle({super.key, required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 22,
    backgroundColor: color.withValues(alpha: 0.12),
    child: Icon(icon, color: color),
  );
}

/// Initials of a person, always in the same colour for the same name.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key});
  final String name;

  static const _colors = [
    Color(0xFF0F6B5C),
    Color(0xFF6750A4),
    Color(0xFFB4541A),
    Color(0xFF1769AA),
    Color(0xFFB0457B),
    Color(0xFF6F4E37),
  ];

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = [words.first, if (words.length > 1) words.last].map((w) => w.characters.take(1)).join();
    final color = _colors[name.codeUnits.fold(0, (sum, unit) => sum + unit) % _colors.length];
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: 22,
        backgroundColor: color.withValues(alpha: 0.14),
        child: Text(
          initials,
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Shown instead of an empty list. Scrollable, so pull-to-refresh still works.
class EmptyList extends StatelessWidget {
  const EmptyList({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(40),
      children: [
        Appear(
          child: Column(
            spacing: 20,
            children: [
              // The icon in a cup-coloured circle with a few beans around it.
              SizedBox.square(
                dimension: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: colors.primaryContainer,
                      child: Icon(icon, size: 44, color: colors.primary),
                    ),
                    const Positioned(top: 4, right: 10, child: CoffeeBean(size: 22, angle: 0.6)),
                    const Positioned(bottom: 10, left: 4, child: CoffeeBean(size: 18, angle: -0.5)),
                    const Positioned(bottom: 0, right: 22, child: CoffeeBean(size: 13, angle: 1.9)),
                  ],
                ),
              ),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One row of filters that scrolls sideways; exactly one is selected.
class FilterChips<T> extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.iconOf,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final IconData Function(T option) iconOf;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      spacing: 8,
      children: [
        for (final MapEntry(:key, :value) in options.entries)
          ChoiceChip(
            avatar: Icon(iconOf(key)),
            label: Text(value),
            selected: key == selected,
            onSelected: (_) => onSelected(key),
          ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

String? notEmpty(String? value) => value == null || value.trim().isEmpty ? 'Bu alan gerekli' : null;

/// For searching: ignores case and Turkish accents, so "sut" and "SÜT" both find "Süt".
String searchKey(String text) {
  const from = 'İIıŞşĞğÜüÖöÇç';
  const to = 'iiissgguuoocc';
  return text.split('').map((c) => from.contains(c) ? to[from.indexOf(c)] : c.toLowerCase()).join();
}

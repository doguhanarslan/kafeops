import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../session.dart';
import '../widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    decorated: true,
    children: [
      const SizedBox(height: 32),
      Align(
        alignment: Alignment.centerLeft,
        child: CircleAvatar(
          radius: 36,
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: Icon(Icons.coffee, size: 36, color: Theme.of(context).colorScheme.onPrimary),
        ),
      ),
      Text(appName, style: Theme.of(context).textTheme.headlineLarge),
      Text('Devam etmek için giriş yap.', style: Theme.of(context).textTheme.bodyLarge),
      EmailField(controller: _email),
      PasswordField(controller: _password, validator: notEmpty),
      SubmitButton(
        label: 'Giriş yap',
        onSubmit: () => ref.read(sessionProvider.notifier).logIn(_email.text.trim(), _password.text),
      ),
      OutlinedButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RegisterScreen())),
        child: const Text('Hesap oluştur'),
      ),
    ],
  );
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Hesap oluştur',
    decorated: true,
    children: [
      TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Ad soyad'),
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
        maxLength: 100,
        validator: notEmpty,
      ),
      EmailField(controller: _email),
      PasswordField(
        controller: _password,
        helperText: 'En az 8 karakter',
        validator: (value) => (value ?? '').length < 8 ? 'Şifre en az 8 karakter olmalı' : null,
      ),
      SubmitButton(
        label: 'Hesap oluştur',
        onSubmit: () =>
            ref.read(sessionProvider.notifier).register(_name.text.trim(), _email.text.trim(), _password.text),
      ),
    ],
  );
}

class EmailField extends StatelessWidget {
  const EmailField({super.key, required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    decoration: const InputDecoration(labelText: 'E-posta'),
    keyboardType: TextInputType.emailAddress,
    autocorrect: false,
    autofillHints: const [AutofillHints.email],
    textInputAction: TextInputAction.next,
    validator: (value) =>
        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((value ?? '').trim()) ? null : 'Geçerli bir e-posta yaz',
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.validator, this.helperText});
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final String? helperText;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  var _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    decoration: InputDecoration(
      labelText: 'Şifre',
      helperText: widget.helperText,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Şifreyi göster' : 'Şifreyi gizle',
        icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
    obscureText: _hidden,
    autofillHints: const [AutofillHints.password],
    validator: widget.validator,
  );
}

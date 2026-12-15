import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'services/auth_repository.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.repository});

  final AuthRepository repository;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();

  bool register = false;
  bool pending = false;
  String? error;

  Future<void> submit() async {
    if (pending || !form.currentState!.validate()) return;
    setState(() {
      pending = true;
      error = null;
    });
    try {
      final address = email.text.trim();
      if (register) {
        await widget.repository.signUp(address, password.text);
      } else {
        await widget.repository.signIn(address, password.text);
      }
    } on FirebaseAuthException catch (exception) {
      if (!mounted) return;
      setState(() {
        error = switch (exception.code) {
          'email-already-in-use' =>
            'Обліковий запис із цією адресою вже існує.',
          'invalid-email' => 'Перевірте адресу електронної пошти.',
          'weak-password' => 'Пароль занадто короткий.',
          'network-request-failed' => 'Сервіс входу недоступний.',
          'too-many-requests' => 'Забагато спроб. Спробуйте пізніше.',
          _ => 'Не вдалося ввійти. Перевірте адресу й пароль.',
        };
      });
    } finally {
      if (mounted) setState(() => pending = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Навчальні завдання')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    register ? 'Реєстрація' : 'Вхід',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Електронна пошта',
                    ),
                    validator: (value) =>
                        value != null && value.trim().contains('@')
                        ? null
                        : 'Уведіть адресу електронної пошти',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Пароль'),
                    validator: (value) => (value?.length ?? 0) >= 6
                        ? null
                        : 'Уведіть щонайменше 6 символів',
                    onFieldSubmitted: (_) => submit(),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: pending ? null : submit,
                    child: Text(register ? 'Зареєструватися' : 'Увійти'),
                  ),
                  TextButton(
                    onPressed: pending
                        ? null
                        : () => setState(() {
                            register = !register;
                            password.clear();
                            error = null;
                          }),
                    child: Text(
                      register
                          ? 'Повернутися до входу'
                          : 'Створити обліковий запис',
                    ),
                  ),
                  if (pending) const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

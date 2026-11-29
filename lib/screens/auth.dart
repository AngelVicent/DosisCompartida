import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'invitations.dart' show AcceptInvitationScreen;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final outcome = context.read<AppStore>().login(_email.text, _password.text);
    if (!mounted) return;
    setState(() {
      switch (outcome.result) {
        case LoginResult.ok:
          _error = null;
        case LoginResult.invalid:
          _error = 'Correo o contraseña incorrectos.';
        case LoginResult.locked:
          _error =
              'Cuenta bloqueada temporalmente. Intenta de nuevo a las ${fmtHm(outcome.until!)}.';
      }
    });
  }

  Widget _demo(String email, String action) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
    ),
    onPressed: () => setState(() {
      _email.text = email;
      _password.text = 'cuidado123';
    }),
    child: Text(
      action,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            const PhotoBanner(
              image: AppImages.care,
              height: 240,
              radius: 22,
              alignment: Alignment(0.4, -0.3),
              title: 'Dosis compartida',
            ),
            const SizedBox(height: 20),
            LabeledField(
              'Correo electrónico',
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textCapitalization: TextCapitalization.none,
                autofillHints: const [AutofillHints.username],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'correo@ejemplo.com',
                ),
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              'Contraseña',
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(hintText: 'Contraseña'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppTheme.alert,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            AppButton(
              'Iniciar sesión',
              onPressed: _email.text.isEmpty || _password.text.isEmpty
                  ? null
                  : _submit,
            ),
            const SizedBox(height: 12),
            AppButton(
              'Tengo una invitación',
              kind: BtnKind.secondary,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AcceptInvitationScreen(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            CardBox(
              kind: CardKind.highlighted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cuentas de demostración',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  _demo('medico@correo.com', 'Usar cuenta del médico'),
                  _demo('ana@correo.com', 'Usar cuenta del administrador'),
                  _demo('luis@correo.com', 'Usar cuenta de cuidador'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

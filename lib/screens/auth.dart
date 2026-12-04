import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'invitations.dart' show AcceptInvitationScreen;
import 'patient.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _lastChance = false;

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
      _lastChance = outcome.attemptsLeft != null;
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

  Widget _demo(String role, String email, String action) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$role: $email · cuidado123', style: const TextStyle(fontSize: 13)),
      TextButton(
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
      ),
    ],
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
              subtitle: 'Médico y cuidadores coordinados en el cuidado de quien más quieres',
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
            if (_lastChance) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.alert.withValues(alpha: 0.1),
                  border: Border.all(color: AppTheme.alert),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppTheme.alert),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Te queda 1 intento antes de bloquear la cuenta.',
                        style: TextStyle(
                          color: AppTheme.alert,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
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
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RecoverScreen()),
              ),
              child: const Text(
                '¿Olvidaste tu contraseña?',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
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
            const SizedBox(height: 8),
            Text(
              'Tras más de 3 intentos fallidos la cuenta se bloquea 15 minutos y se avisa a su dueño.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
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
                  const SizedBox(height: 6),
                  _demo(
                    'Médico',
                    'medico@correo.com',
                    'Usar cuenta del médico',
                  ),
                  const SizedBox(height: 4),
                  _demo(
                    'Cuidador administrador',
                    'ana@correo.com',
                    'Usar cuenta del administrador',
                  ),
                  const SizedBox(height: 4),
                  _demo(
                    'Cuidador',
                    'luis@correo.com',
                    'Usar cuenta de cuidador',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CardBox(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PatientComingSoonScreen(),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.elderly, color: AppTheme.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Soy el paciente',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Pill('Próximamente', kind: PillKind.warn),
                  Icon(Icons.chevron_right, color: AppTheme.textSoft),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecoverScreen extends StatefulWidget {
  const RecoverScreen({super.key});

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
  final _email = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar contraseña')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Escribe el correo con el que te registraste. Te enviaremos un enlace válido por 30 minutos.',
          ),
          const SizedBox(height: 14),
          LabeledField(
            'Correo electrónico',
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'correo@ejemplo.com'),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            'Enviar instrucciones',
            onPressed: _email.text.contains('@')
                ? () => setState(() => _sent = true)
                : null,
          ),
          if (_sent) ...[
            const SizedBox(height: 14),
            // Misma respuesta exista o no la cuenta.
            const CardBox(
              child: Text(
                'Si el correo está registrado, recibirás instrucciones.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

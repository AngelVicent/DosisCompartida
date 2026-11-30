import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';

String _roleShort(UserRole r) => switch (r) {
  UserRole.doctor => 'Médico',
  UserRole.caregiverAdmin => 'Administrador',
  UserRole.caregiver => 'Cuidador',
};

// ---------- Invitar (solo cuidador administrador) ----------

/// Quien invita solo escribe el correo. La contraseña la crea la persona invitada.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.role});
  final UserRole role;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final _email = TextEditingController();
  late UserRole _role = widget.role;
  bool _hasShift = false;
  int _start = 480;
  int _end = 960;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool start) async {
    final current = start ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (current ~/ 60) % 24, minute: current % 60),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked == null) return;
    var m = picked.hour * 60 + picked.minute;
    if (!start && m == 0) m = 1440;
    setState(() => start ? _start = m : _end = m);
  }

  void _create() {
    final store = context.read<AppStore>();
    final shift = _role != UserRole.doctor && _hasShift;
    final result = store.createInvitation(
      _email.text,
      _role,
      shiftStart: shift ? _start : null,
      shiftEnd: shift ? _end : null,
    );
    if (result.error != null) {
      setState(() => _error = result.error);
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => InvitationReadyScreen(invitationId: result.invitation!.id, code: result.code!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roles = context.read<AppStore>().assignableRoles(isNew: true);
    return Scaffold(
      appBar: AppBar(title: Text('Invitar ${roleLabel(_role).toLowerCase()}')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            kind: CardKind.highlighted,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_outline, color: AppTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Solo escribe su correo, que será su usuario. Se creará un enlace de un solo uso para que se '
                    'dé de alta con su propia contraseña. Nadie más la conoce, ni siquiera tú.',
                    style: TextStyle(fontSize: 14, color: AppTheme.text),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (roles.length > 1) ...[
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<UserRole>(
                showSelectedIcon: false,
                segments: [for (final r in roles) ButtonSegment(value: r, label: Text(_roleShort(r)))],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(roleDescription(_role), style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
          const SizedBox(height: 14),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: 'Correo de la persona (será su usuario)',
              hintText: 'nombre@ejemplo.com',
            ),
          ),
          const SizedBox(height: 12),
          if (_role != UserRole.doctor)
            CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Asignar turno'),
                    value: _hasShift,
                    onChanged: (v) => setState(() => _hasShift = v),
                  ),
                  if (_hasShift) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Inicio'),
                      trailing: Pill(fmtMinutes(_start), kind: PillKind.on),
                      onTap: () => _pickTime(true),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Fin (00:00 = medianoche)'),
                      trailing: Pill(fmtMinutes(_end), kind: PillKind.on),
                      onTap: () => _pickTime(false),
                    ),
                  ],
                ],
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          AppButton('Crear enlace de invitación', onPressed: _email.text.trim().isEmpty ? null : _create),
        ],
      ),
    );
  }
}

// ---------- Invitación lista: enlace para compartir ----------

class InvitationReadyScreen extends StatelessWidget {
  const InvitationReadyScreen({super.key, required this.invitationId, required this.code});
  final String invitationId;
  final String code;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final inv = store.invitationById(invitationId);
    if (inv == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Invitación')),
        body: const EmptyHint('La invitación no existe.'),
      );
    }
    final link = store.invitationLink(inv, code).toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Invitación lista')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PhotoBanner(
            image: AppImages.care,
            height: 150,
            title: 'Enlace listo para ${firstName(inv.email.split('@').first)}',
            subtitle: '${roleLabel(inv.role)} · ${inv.email}',
          ),
          const SizedBox(height: 14),
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.link, color: AppTheme.primary),
                    SizedBox(width: 6),
                    Text('Enlace de invitación', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(link, style: const TextStyle(fontSize: 14, color: AppTheme.primary)),
                const SizedBox(height: 8),
                Text(
                  'Un solo uso · vence el ${fmtDateTime(inv.expiresAt)}',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            'Compartir enlace',
            onPressed: () => SharePlus.instance.share(
              ShareParams(text: store.invitationMessage(inv, code), subject: 'Invitación a Dosis Compartida'),
            ),
          ),
          const SizedBox(height: 8),
          AppButton(
            'Copiar enlace',
            kind: BtnKind.secondary,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) showSnack(context, 'Enlace copiado.');
            },
          ),
          const SizedBox(height: 14),
          Text(
            'Mándalo solo a esa persona. Al abrirlo en su teléfono, la app le pedirá su nombre y que cree su '
            'contraseña. Por seguridad, el enlace no se vuelve a mostrar: si se pierde, reenvía la invitación y '
            'se generará uno nuevo.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 14),
          AppButton('Listo', kind: BtnKind.secondary, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}

// ---------- Crear la cuenta desde el enlace ----------

/// Se abre al tocar el enlace (con [email] y [code] ya llenos),
/// donde se puede pegar el enlace si la app de mensajes no lo deja tocar.
class AcceptInvitationScreen extends StatefulWidget {
  const AcceptInvitationScreen({super.key, this.email, this.code});
  final String? email;
  final String? code;

  @override
  State<AcceptInvitationScreen> createState() => _AcceptInvitationScreenState();
}

class _AcceptInvitationScreenState extends State<AcceptInvitationScreen> {
  final _link = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _license = TextEditingController();
  final _specialty = TextEditingController();
  String _email = '';
  String _code = '';
  Invitation? _invitation; // se llena al validar el enlace
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.email != null && widget.code != null) {
      _email = widget.email!;
      _code = widget.code!;
      // Se valida después del primer cuadro (validar puede guardar un intento fallido).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.read<AppStore>().currentCaregiver == null) _check();
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_link, _name, _password, _confirm, _license, _specialty]) {
      c.dispose();
    }
    super.dispose();
  }

  void _useLink() {
    final parsed = parseInvitationLink(_link.text);
    if (parsed == null) {
      setState(() => _error = 'Ese no parece un enlace de invitación. Cópialo completo del mensaje que te llegó.');
      return;
    }
    _email = parsed.email;
    _code = parsed.code;
    _check();
  }

  void _check() {
    final result = context.read<AppStore>().checkInvitation(_email, _code);
    setState(() {
      _error = result.error;
      _invitation = result.invitation;
    });
  }

  void _accept() {
    final error = context.read<AppStore>().acceptInvitation(
      email: _email,
      code: _code,
      name: _name.text,
      password: _password.text,
      confirm: _confirm.text,
      license: _license.text,
      specialty: _specialty.text,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    // La sesión ya quedó iniciada: se vuelve a la pantalla principal de su nivel.
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _error!,
            style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final session = store.currentCaregiver;
    final inv = _invitation;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear tu cuenta')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          const PhotoBanner(
            image: AppImages.care,
            height: 150,
            title: 'Te damos la bienvenida',
            subtitle: 'Crea tu cuenta con tu propia contraseña',
          ),
          const SizedBox(height: 16),
          if (session != null) ...[
            CardBox(
              kind: CardKind.warning,
              child: Text('Hay una sesión abierta (${session.name}). Para crear una cuenta nueva, primero ciérrala.'),
            ),
            const SizedBox(height: 12),
            AppButton(
              'Cerrar sesión y continuar',
              onPressed: () {
                store.logout();
                if (_email.isNotEmpty && _code.isNotEmpty) _check();
              },
            ),
          ] else if (inv == null) ...[
            if (widget.email == null) ...[
              const Text('Pega aquí el enlace de invitación que te enviaron.'),
              const SizedBox(height: 12),
              TextField(
                controller: _link,
                autocorrect: false,
                keyboardType: TextInputType.url,
                minLines: 1,
                maxLines: 3,
                onChanged: (_) => setState(() => _error = null),
                decoration: const InputDecoration(
                  labelText: 'Enlace de invitación',
                  hintText: 'cuidadofamiliar://app/invitacion?...',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.content_paste),
                  label: const Text('Pegar'),
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null) setState(() => _link.text = data!.text!);
                  },
                ),
              ),
            ],
            _errorText(),
            if (widget.email == null) ...[
              const SizedBox(height: 12),
              AppButton('Continuar', onPressed: _link.text.trim().isEmpty ? null : _useLink),
            ],
          ] else ...[
            CardBox(
              kind: CardKind.success,
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: AppTheme.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Invitación válida para ${inv.email} como ${roleLabel(inv.role).toLowerCase()}.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre completo'),
            ),
            if (inv.role == UserRole.doctor) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _license,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Cédula profesional'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _specialty,
                decoration: const InputDecoration(labelText: 'Especialidad'),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(labelText: 'Crea tu contraseña'),
            ),
            const SizedBox(height: 4),
            Text(
              'Al menos 8 caracteres, con letras y números.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(labelText: 'Repite la contraseña'),
            ),
            _errorText(),
            const SizedBox(height: 16),
            AppButton('Crear mi cuenta', onPressed: _accept),
          ],
        ],
      ),
    );
  }
}

class GenericInviteScreen extends StatefulWidget {
  const GenericInviteScreen({super.key});

  @override
  State<GenericInviteScreen> createState() => _GenericInviteScreenState();
}

class _GenericInviteScreenState extends State<GenericInviteScreen> {
  late UserRole _role;
  late int _maxUses;
  String? _error;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final roles = store.assignableRoles(isNew: true);
    _role = roles.contains(UserRole.caregiverAdmin)
        ? UserRole.caregiverAdmin
        : UserRole.caregiver;
    _maxUses = store.isCaregiverAdmin ? 1 : 5;
  }

  void _create() {
    final result = context.read<AppStore>().createSignupLink(
      _role,
      maxUses: _maxUses,
    );
    if (result.error != null) {
      setState(() => _error = result.error);
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => SignupLinkReadyScreen(link: result.link!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final roles = store.assignableRoles(isNew: true);
    if (roles.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Crear enlace de registro')),
        body: const EmptyHint(
          'Solo el médico y el cuidador administrador pueden crear enlaces de registro.',
        ),
      );
    }
    final singleUse = store.isCaregiverAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear enlace de registro')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            kind: CardKind.highlighted,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.link, color: AppTheme.primary),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cualquier persona con el enlace podrá crear su cuenta con su propio correo y contraseña. '
                    '${singleUse ? 'Este enlace permite una sola alta en este dispositivo.' : 'El límite de altas solo se cuenta en cada dispositivo.'} '
                    'No se puede revocar una vez compartido.',
                    style: TextStyle(fontSize: 14, color: AppTheme.text),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (roles.length > 1) ...[
            SegmentedButton<UserRole>(
              showSelectedIcon: false,
              segments: [
                for (final r in roles)
                  ButtonSegment(value: r, label: Text(_roleShort(r))),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            roleDescription(_role),
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 14),
          if (singleUse)
            Text(
              'Una sola alta. Vigencia: 72 horas.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            )
          else ...[
            StepperRow(
              label: 'Altas permitidas',
              value: _maxUses,
              min: 1,
              max: 50,
              step: 1,
              onChanged: (v) => setState(() => _maxUses = v),
            ),
            Text(
              'Vigencia: 72 horas. Cada dispositivo cuenta sus propias altas con este enlace.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
          ],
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
          const SizedBox(height: 16),
          AppButton('Crear enlace de registro', onPressed: _create),
        ],
      ),
    );
  }
}

class SignupLinkReadyScreen extends StatelessWidget {
  const SignupLinkReadyScreen({super.key, required this.link});
  final SignupLink link;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final uri = store.signupUri(link).toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Enlace de registro listo')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PhotoBanner(
            image: AppImages.care,
            height: 150,
            title: 'Enlace listo',
            subtitle:
                '${roleLabel(link.role)} · ${link.maxUses == 1 ? 'una sola alta' : 'hasta ${link.maxUses} altas'}',
          ),
          const SizedBox(height: 14),
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.link, color: AppTheme.primary),
                    SizedBox(width: 6),
                    Text(
                      'Enlace de registro',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  uri,
                  style: const TextStyle(fontSize: 14, color: AppTheme.primary),
                ),
                const SizedBox(height: 8),
                Text(
                  'Vence el ${fmtDateTime(link.expiresAt)}. Quien lo abra elegirá su correo y contraseña.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            'Compartir enlace',
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text: store.signupMessage(link),
                subject: 'Registro en Dosis Compartida',
              ),
            ),
          ),
          const SizedBox(height: 8),
          AppButton(
            'Copiar enlace',
            kind: BtnKind.secondary,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: uri));
              if (context.mounted) showSnack(context, 'Enlace copiado.');
            },
          ),
          const SizedBox(height: 14),
          Text(
            'Compártelo solo con las personas autorizadas: no se puede revocar y el límite de altas solo se '
            'cuenta en cada dispositivo.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 14),
          AppButton(
            'Listo',
            kind: BtnKind.secondary,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key, this.link});
  final SignupLink? link;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _link = TextEditingController();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _license = TextEditingController();
  final _specialty = TextEditingController();
  SignupLink? _linkData;
  bool _valid = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.link != null) {
      _linkData = widget.link;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.read<AppStore>().currentCaregiver == null) {
          _check();
        } else {
          setState(
            () => _error =
                'Hay una sesión abierta. Ciérrala para crear una cuenta nueva.',
          );
        }
      });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _link,
      _email,
      _name,
      _password,
      _confirm,
      _license,
      _specialty,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _useLink() {
    final parsed = parseSignupLink(_link.text);
    if (parsed == null) {
      setState(
        () => _error = 'Ese no parece un enlace de registro. Cópialo completo del mensaje.',
      );
      return;
    }
    setState(() {
      _linkData = parsed;
      _valid = false;
      _error = null;
    });
    _check();
  }

  void _check() {
    final link = _linkData;
    if (link == null) return;
    final error = context.read<AppStore>().checkSignupLink(link);
    setState(() {
      _error = error;
      _valid = error == null;
    });
  }

  void _accept() {
    final link = _linkData;
    if (link == null || !_valid) return;
    final error = context.read<AppStore>().acceptSignupLink(
      link: link,
      email: _email.text,
      name: _name.text,
      password: _password.text,
      confirm: _confirm.text,
      license: _license.text,
      specialty: _specialty.text,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _error!,
            style: const TextStyle(
              color: AppTheme.alert,
              fontWeight: FontWeight.w600,
            ),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final session = store.currentCaregiver;
    final link = _linkData;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear tu cuenta')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          const PhotoBanner(
            image: AppImages.care,
            height: 150,
            title: 'Te damos la bienvenida',
            subtitle: 'Crea tu cuenta con tu propio correo y contraseña',
          ),
          const SizedBox(height: 16),
          if (session != null) ...[
            CardBox(
              kind: CardKind.warning,
              child: Text(
                'Hay una sesión abierta (${session.name}). Para crear una cuenta nueva, primero ciérrala.',
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              'Cerrar sesión y continuar',
              onPressed: () {
                store.logout();
                _check();
              },
            ),
            _errorText(),
          ] else if (link == null) ...[
            const Text('Pega aquí el enlace de registro que te enviaron.'),
            const SizedBox(height: 12),
            TextField(
              controller: _link,
              autocorrect: false,
              keyboardType: TextInputType.url,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => setState(() => _error = null),
              decoration: const InputDecoration(
                labelText: 'Enlace de registro',
                hintText: 'cuidadofamiliar://app/registro?...',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.content_paste),
                label: const Text('Pegar'),
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) {
                    setState(() => _link.text = data!.text!);
                  }
                },
              ),
            ),
            _errorText(),
            const SizedBox(height: 12),
            AppButton(
              'Continuar',
              onPressed: _link.text.trim().isEmpty ? null : _useLink,
            ),
          ] else if (!_valid) ...[
            CardBox(
              kind: CardKind.warning,
              child: Text(_error ?? 'Este enlace no se puede usar.'),
            ),
            const SizedBox(height: 12),
            AppButton(
              'Probar otro enlace',
              kind: BtnKind.secondary,
              onPressed: () => setState(() {
                _linkData = null;
                _valid = false;
                _error = null;
              }),
            ),
          ] else ...[
            CardBox(
              kind: CardKind.success,
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: AppTheme.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Enlace válido para ${roleLabel(link.role).toLowerCase()}.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textCapitalization: TextCapitalization.none,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre completo'),
            ),
            if (link.role == UserRole.doctor) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _license,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Cédula profesional',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _specialty,
                decoration: const InputDecoration(labelText: 'Especialidad'),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(
                labelText: 'Crea tu contraseña',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Al menos 8 caracteres, con letras y números.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(
                labelText: 'Repite la contraseña',
              ),
            ),
            _errorText(),
            const SizedBox(height: 16),
            AppButton('Crear mi cuenta', onPressed: _accept),
          ],
        ],
      ),
    );
  }
}

// ---------- Cambiar mi contraseña (Ajustes) ----------

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final error = context.read<AppStore>().changePassword(_current.text, _next.text, _confirm.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Contraseña actualizada.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cambiar contraseña')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Contraseña actual'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _next,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'Nueva contraseña'),
          ),
          const SizedBox(height: 4),
          Text(
            'Al menos 8 caracteres, con letras y números.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Repite la nueva contraseña'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          AppButton('Guardar', onPressed: _save),
        ],
      ),
    );
  }
}

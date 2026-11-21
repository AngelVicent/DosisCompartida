import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'doctor.dart' show AllergiesCard, PatientHeader, PrescriptionsListScreen;
import 'invitations.dart' show InvitationReadyScreen, InviteScreen;

/// Pestaña "Familia" de los cuidadores.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  Widget _link(BuildContext context, String title, String subtitle, IconData icon, Widget page) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CardBox(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: AppTheme.primaryLight, shape: BoxShape.circle),
              child: Icon(icon, color: AppTheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(subtitle, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: AppTheme.textSoft),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final last = store.data.prescriptions.isEmpty ? null : store.data.prescriptions.first;
    return Scaffold(
      appBar: AppBar(title: const Text('Familia')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PhotoBanner(
            image: AppImages.care,
            height: 160,
            alignment: const Alignment(0.4, -0.3),
            title: 'Cuidamos juntos a ${store.data.patient.nickname}',
            subtitle: '${store.activeCaregivers.length} cuidadores · ${store.activeDoctors.length} médico',
          ),
          const SizedBox(height: 14),
          // El cuidador administrador agrega y da de baja a los demás cuidadores desde aquí.
          if (store.isCaregiverAdmin)
            _link(
              context,
              'Administrar cuidadores',
              '${store.activeRegularCaregivers.length} cuidadores · agrega, edita o da de baja',
              Icons.manage_accounts_outlined,
              const CaregiversScreen(),
            ),
          _link(
            context,
            'Perfil del paciente',
            store.data.patient.fullName,
            Icons.badge_outlined,
            const PatientProfileScreen(),
          ),
          _link(
            context,
            'Recetas del médico',
            last == null ? 'Sin recetas todavía' : 'Última: ${fmtDayMonthYear(last.createdAt)} · ${last.doctorName}',
            Icons.receipt_long_outlined,
            const PrescriptionsListScreen(),
          ),
          if (!store.isCaregiverAdmin)
            _link(
              context,
              'Equipo de cuidado',
              '${store.activeCaregivers.length} cuidadores y su médico',
              Icons.people_outline,
              const CaregiversScreen(),
            ),
          _link(
            context,
            'Historial y reporte',
            'Cumplimiento y registro de dosis',
            Icons.bar_chart,
            const HistoryScreen(),
          ),
        ],
      ),
    );
  }
}

// ---------- Perfil del paciente (lectura para los cuidadores) ----------

class PatientProfileScreen extends StatelessWidget {
  const PatientProfileScreen({super.key});

  Widget _block(String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final p = store.data.patient;
    return Scaffold(
      appBar: AppBar(title: Text('Perfil de ${p.nickname}')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PatientHeader(patient: p),
          const SizedBox(height: 12),
          AllergiesCard(patient: p),
          const SizedBox(height: 12),
          _block('Padecimientos', Text(p.conditions.isEmpty ? 'Sin registrar' : p.conditions)),
          if (p.background.isNotEmpty) _block('Antecedentes', Text(p.background)),
          _block(
            'Medicamentos prescritos',
            Column(
              children: [
                if (store.activeMedications.isEmpty) const Text('Sin medicamentos activos'),
                for (final m in store.activeMedications)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(child: Text(m.fullName)),
                        Text(m.doseText, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (store.isDoctor)
            AppButton(
              'Editar expediente',
              kind: BtnKind.secondary,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PatientEditScreen()),
              ),
            )
          else
            Text('El expediente lo actualiza el médico.', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
        ],
      ),
    );
  }
}

/// Edición del expediente (solo el médico).
class PatientEditScreen extends StatefulWidget {
  const PatientEditScreen({super.key});

  @override
  State<PatientEditScreen> createState() => _PatientEditScreenState();
}

class _PatientEditScreenState extends State<PatientEditScreen> {
  late final Patient _draft;
  late final TextEditingController _full;
  late final TextEditingController _nick;
  late final TextEditingController _record;
  late final TextEditingController _conditions;
  late final TextEditingController _allergies;
  late final TextEditingController _background;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft = context.read<AppStore>().data.patient.copy();
    _full = TextEditingController(text: _draft.fullName);
    _nick = TextEditingController(text: _draft.nickname);
    _record = TextEditingController(text: _draft.recordNumber);
    _conditions = TextEditingController(text: _draft.conditions);
    _allergies = TextEditingController(text: _draft.allergies.join(', '));
    _background = TextEditingController(text: _draft.background);
  }

  @override
  void dispose() {
    for (final c in [_full, _nick, _record, _conditions, _allergies, _background]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    _draft
      ..fullName = _full.text.trim()
      ..nickname = _nick.text.trim().isEmpty ? _full.text.trim() : _nick.text.trim()
      ..recordNumber = _record.text.trim()
      ..conditions = _conditions.text.trim()
      ..allergies = _allergies.text.split(',').map((a) => a.trim()).where((a) => a.isNotEmpty).toList()
      ..background = _background.text.trim();
    final error = context.read<AppStore>().updatePatient(_draft);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar expediente'),
        actions: [
          TextButton(
            onPressed: _full.text.trim().isEmpty ? null : _save,
            child: const Text(
              'Guardar',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _full,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Nombre completo'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nick,
            decoration: const InputDecoration(labelText: 'Cómo le decimos (por ejemplo, Don Pepe)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _record,
            decoration: const InputDecoration(labelText: 'Número de expediente'),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StepperRow(
                  label: 'Edad (años)',
                  value: _draft.age,
                  max: 120,
                  onChanged: (v) => setState(() => _draft.age = v),
                ),
                const SizedBox(height: 8),
                const Text('Sexo'),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  emptySelectionAllowed: true,
                  segments: const [
                    ButtonSegment(value: 'Femenino', label: Text('Femenino')),
                    ButtonSegment(value: 'Masculino', label: Text('Masculino')),
                  ],
                  selected: {if (_draft.sex.isNotEmpty) _draft.sex},
                  onSelectionChanged: (s) => setState(() => _draft.sex = s.isEmpty ? '' : s.first),
                ),
                const SizedBox(height: 12),
                const Text('Tipo de sangre'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final t in bloodTypes)
                      ChoiceChip(
                        label: Text(t),
                        selected: _draft.bloodType == t,
                        onSelected: (on) => setState(() => _draft.bloodType = on ? t : ''),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _conditions,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Diagnósticos y padecimientos'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _allergies,
            decoration: const InputDecoration(labelText: 'Alergias (separadas por comas)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _background,
            minLines: 2,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Antecedentes', alignLabelWithHint: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Equipo de cuidado ----------
// El médico invita a los cuidadores administradores; el cuidador administrador, a los demás cuidadores.
// Las cuentas se crean por invitación: cada persona crea su propia contraseña.

String _roleShort(UserRole r) => switch (r) {
  UserRole.doctor => 'Médico',
  UserRole.caregiverAdmin => 'Administrador',
  UserRole.caregiver => 'Cuidador',
};

class CaregiversScreen extends StatelessWidget {
  const CaregiversScreen({super.key});

  void _edit(BuildContext context, Caregiver account) {
    Navigator.push(
      context,
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => CaregiverFormScreen(caregiver: account)),
    );
  }

  void _invite(BuildContext context, UserRole role) {
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => InviteScreen(role: role)));
  }

  Future<void> _promote(BuildContext context, AppStore store, Caregiver c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('¿Nombrar a ${firstName(c.name)} cuidador administrador?'),
        content: Text(roleDescription(UserRole.caregiverAdmin)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Nombrar')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final error = store.promoteToCaregiverAdmin(c.id);
    showSnack(context, error ?? '${firstName(c.name)} ahora es cuidador administrador.');
  }

  void _resend(BuildContext context, AppStore store, Invitation inv) {
    final result = store.resendInvitation(inv.id);
    if (result.error != null) {
      showSnack(context, result.error!);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InvitationReadyScreen(invitationId: inv.id, code: result.code!),
      ),
    );
  }

  Future<void> _revoke(BuildContext context, AppStore store, Invitation inv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Cancelar la invitación?'),
        content: Text('El código enviado a ${inv.email} dejará de funcionar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Cancelar invitación', style: TextStyle(color: AppTheme.alert)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final error = store.revokeInvitation(inv.id);
    if (error != null) showSnack(context, error);
  }

  Widget _row(BuildContext context, AppStore store, Caregiver c) {
    final canEdit = store.canManageAccount(c);
    final canPromote = store.isDoctor && c.role == UserRole.caregiver;
    final subtitle = c.isDoctor
        ? ['Médico', if (c.specialty.isNotEmpty) c.specialty, c.email].join(' · ')
        : '${roleLabel(c.role)} · ${c.shiftText ?? 'sin turno'}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        onTap: canEdit
            ? () => _edit(context, c.copy())
            : canPromote
            ? () => _promote(context, store, c)
            : null,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.id == store.currentCaregiver?.id ? '${c.name} (tú)' : c.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(subtitle, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                ],
              ),
            ),
            if (c.isOnShift())
              const Pill('En turno', kind: PillKind.on)
            else if (canEdit)
              const Pill('Editar')
            else if (canPromote)
              const Pill('Nombrar admin'),
          ],
        ),
      ),
    );
  }

  Widget _invitationRow(BuildContext context, AppStore store, Invitation inv) {
    final status = inv.isExpired
        ? 'Vencida'
        : inv.failedAttempts >= 5
        ? 'Bloqueada por intentos'
        : 'Vence ${fmtDayMonth(inv.expiresAt)} ${fmtHm(inv.expiresAt)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        kind: inv.isUsable ? CardKind.plain : CardKind.warning,
        child: Row(
          children: [
            const Icon(Icons.mail_outline, color: AppTheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(inv.email, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  Text('${roleLabel(inv.role)} · $status', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Reenviar invitación',
              icon: const Icon(Icons.refresh),
              onPressed: () => _resend(context, store, inv),
            ),
            IconButton(
              tooltip: 'Cancelar invitación',
              icon: const Icon(Icons.close, color: AppTheme.alert),
              onPressed: () => _revoke(context, store, inv),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _group(BuildContext context, AppStore store, String title, List<Caregiver> people, String empty) => [
    SectionTitle(title),
    if (people.isEmpty) EmptyHint(empty),
    for (final c in people) _row(context, store, c),
    const SizedBox(height: 8),
  ];

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final invitations = store.manageableInvitations;
    return Scaffold(
      appBar: AppBar(title: Text(store.isDoctor ? 'Cuidadores' : 'Equipo de cuidado')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (store.isDoctor && store.activeCaregiverAdmins.isEmpty) ...[
            CardBox(
              kind: CardKind.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Falta un cuidador administrador', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Invítalo por correo o nombra a uno de los cuidadores. Él agregará a los demás y pagará las reposiciones.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (invitations.isNotEmpty) ...[
            const SectionTitle('Invitaciones pendientes'),
            for (final inv in invitations) _invitationRow(context, store, inv),
            const SizedBox(height: 8),
          ],
          ..._group(context, store, 'Médico tratante', store.activeDoctors, 'Sin médico.'),
          ..._group(
            context,
            store,
            'Cuidadores administradores',
            store.activeCaregiverAdmins,
            'Aún no hay cuidador administrador.',
          ),
          ..._group(context, store, 'Cuidadores', store.activeRegularCaregivers, 'Aún no hay cuidadores.'),
          if (store.isDoctor)
            AppButton('+ Invitar cuidador administrador', onPressed: () => _invite(context, UserRole.caregiverAdmin))
          else if (store.isCaregiverAdmin)
            AppButton('+ Invitar cuidador', onPressed: () => _invite(context, UserRole.caregiver)),
        ],
      ),
    );
  }
}

/// Edición de una cuenta existente. No se puede ver ni cambiar la contraseña ni el correo de otra
/// persona: cada quien cambia su contraseña en Ajustes.
class CaregiverFormScreen extends StatefulWidget {
  const CaregiverFormScreen({super.key, required this.caregiver});
  final Caregiver caregiver;

  @override
  State<CaregiverFormScreen> createState() => _CaregiverFormScreenState();
}

class _CaregiverFormScreenState extends State<CaregiverFormScreen> {
  late final _name = TextEditingController(text: widget.caregiver.name);
  late final _license = TextEditingController(text: widget.caregiver.license);
  late final _specialty = TextEditingController(text: widget.caregiver.specialty);
  late UserRole _role = widget.caregiver.role;
  late bool _hasShift = widget.caregiver.shiftStart != null && widget.caregiver.shiftEnd != null;
  late int _start = widget.caregiver.shiftStart ?? 480;
  late int _end = widget.caregiver.shiftEnd ?? 960;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _license, _specialty]) {
      c.dispose();
    }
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
    if (!start && m == 0) m = 1440; // 00:00 al final del turno = medianoche
    setState(() => start ? _start = m : _end = m);
  }

  void _save() {
    final store = context.read<AppStore>();
    final name = _name.text.trim();
    final isDoctor = _role == UserRole.doctor;
    final shift = !isDoctor && _hasShift;

    String? error;
    if (name.isEmpty) {
      error = 'Escribe el nombre.';
    } else if (isDoctor && _license.text.trim().isEmpty) {
      error = 'Escribe la cédula profesional del médico.';
    } else if (shift && _end <= _start) {
      error = 'La hora de fin debe ser posterior al inicio.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    final updated = widget.caregiver.copy()
      ..name = name
      ..role = _role
      ..license = isDoctor ? _license.text.trim() : ''
      ..specialty = isDoctor ? _specialty.text.trim() : ''
      ..shiftStart = shift ? _start : null
      ..shiftEnd = shift ? _end : null;
    final saveError = store.upsertCaregiver(updated);
    if (saveError != null) {
      setState(() => _error = saveError);
      return;
    }
    Navigator.pop(context);
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Dar de baja a ${_name.text}?'),
        content: const Text('Ya no podrá iniciar sesión ni aparecerá en los turnos.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Dar de baja', style: TextStyle(color: AppTheme.alert)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final message = context.read<AppStore>().deactivateCaregiver(widget.caregiver.id);
    if (message != null) {
      setState(() => _error = message);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final roles = store.assignableRoles(isNew: false);
    final isDoctor = _role == UserRole.doctor;
    final isSelf = widget.caregiver.id == store.currentCaregiver?.id;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar cuenta'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text(
              'Guardar',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (roles.length > 1)
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<UserRole>(
                showSelectedIcon: false,
                segments: [for (final r in roles) ButtonSegment(value: r, label: Text(_roleShort(r)))],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
            )
          else
            Text(roleLabel(_role), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(roleDescription(_role), style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: Row(
              children: [
                const Icon(Icons.mail_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.caregiver.email)),
                const Icon(Icons.lock_outline, size: 18),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'El correo y la contraseña solo los controla su dueño.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 12),
          if (isDoctor) ...[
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
          ] else
            CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tiene turno asignado'),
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
          if (!isSelf) ...[
            const SizedBox(height: 16),
            AppButton('Dar de baja', kind: BtnKind.danger, onPressed: _remove),
          ],
        ],
      ),
    );
  }
}

// ---------- Historial ----------

enum _Period { week, month, custom }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _Period _period = _Period.week;
  DateTime _from = DateTime.now().subtract(const Duration(days: 14));
  DateTime _to = DateTime.now();
  bool _exporting = false;

  (DateTime, DateTime) get _range {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_period) {
      _Period.week => (today.subtract(const Duration(days: 6)), now),
      _Period.month => (today.subtract(const Duration(days: 29)), now),
      _Period.custom => _from.isAfter(_to) ? (_to, _from) : (_from, _to),
    };
  }

  Future<void> _pickDate(bool from) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => from ? _from = picked : _to = picked);
  }

  Future<void> _export(AppStore store, HistoryResult result) async {
    setState(() => _exporting = true);
    try {
      final (from, to) = _range;
      final doc = pw.Document();
      final entries = result.entries.take(150).toList();
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (_) => [
            _pdfText('Reporte de cumplimiento', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            _pdfText('${store.data.patient.fullName} · ${fmtDayMonth(from)} a ${fmtDayMonth(to)}'),
            pw.SizedBox(height: 6),
            _pdfText(
              'Cumplimiento: ${result.percent} % (${result.done} de ${result.total} dosis)',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Divider(),
            for (final e in entries)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    _pdfText(
                      '${fmtDayMonth(e.date)} ${fmtHm(e.date)} · ${e.medName}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    _pdfText(
                      e.status == DoseLogStatus.administered
                          ? 'Administrada${e.caregiver == null ? '' : ' · ${e.caregiver}'}${e.duplicate ? ' (posible duplicado)' : ''}'
                          : 'Omitida',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Reporte-${store.data.patient.nickname.replaceAll(' ', '_')}.pdf');
      await file.writeAsBytes(await doc.save());
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Reporte de cumplimiento'));
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo exportar el reporte.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final (from, to) = _range;
    final result = store.history(from, to);

    return Scaffold(
      appBar: AppBar(title: Text('Historial · ${store.data.patient.nickname}')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<_Period>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Period.week, label: Text('7 días')),
                ButtonSegment(value: _Period.month, label: Text('30 días')),
                ButtonSegment(value: _Period.custom, label: Text('Otro')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ),
          if (_period == _Period.custom) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => _pickDate(true), child: Text('Desde ${fmtDayMonth(_from)}')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(onPressed: () => _pickDate(false), child: Text('Hasta ${fmtDayMonth(_to)}')),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cumplimiento del periodo', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                Text(
                  result.total > 0 ? '${result.percent} %' : '-',
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${result.done} de ${result.total} dosis administradas',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          if (result.days.isNotEmpty) ...[const SizedBox(height: 12), CardBox(child: _DayBars(days: result.days))],
          const SizedBox(height: 12),
          for (final e in result.entries.take(60))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text('${fmtDayMonth(e.date)} · ${fmtHm(e.date)} · ${e.medName}')),
                  const SizedBox(width: 8),
                  if (e.status == DoseLogStatus.administered)
                    Pill(e.duplicate ? 'Duplicado' : 'Administrada', kind: e.duplicate ? PillKind.warn : PillKind.ok)
                  else
                    const Pill('Omitida', kind: PillKind.bad),
                ],
              ),
            ),
          if (result.entries.isEmpty) const EmptyHint('No hay dosis en este periodo.'),
          const SizedBox(height: 8),
          AppButton(
            _exporting ? 'Preparando PDF...' : 'Exportar reporte (PDF)',
            kind: BtnKind.secondary,
            onPressed: result.entries.isEmpty || _exporting ? null : () => _export(store, result),
          ),
        ],
      ),
    );
  }
}

/// Gráfica de barras de cumplimiento por día (0 a 100 %).
class _DayBars extends StatelessWidget {
  const _DayBars({required this.days});
  final List<DayCompliance> days;

  @override
  Widget build(BuildContext context) {
    final showLabels = days.length <= 10;
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: d.ratio == 0 ? 0.03 : d.ratio,
                          child: Container(
                            decoration: BoxDecoration(
                              color: d.ratio >= 0.8 ? AppTheme.primary : AppTheme.accent,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (showLabels)
                      Text(
                        weekdayOrder[d.date.weekday - 1].$1,
                        style: TextStyle(fontSize: 11, color: AppTheme.textSoft),
                      )
                    else
                      const SizedBox(height: 13),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

pw.Widget _pdfText(String text, {pw.TextStyle? style}) => pw.Text(pdfSafe(text), style: style);

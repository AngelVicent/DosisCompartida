import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services.dart';
import '../store.dart';
import '../theme.dart';
import 'invitations.dart' show ChangePasswordScreen;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _logout(BuildContext context, AppStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cerrar sesión', style: TextStyle(color: AppTheme.alert)),
          ),
        ],
      ),
    );
    if (ok == true) store.logout();
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            title,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSoft),
          ),
        ),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(children: children),
        ),
      ],
    ),
  );

  Widget _info(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Text(label),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(color: AppTheme.textSoft),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = store.data.settings;
    final user = store.currentCaregiver;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _section('Accesibilidad', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Texto grande'),
              value: settings.textSizeIndex >= 5,
              onChanged: (on) => store.mutate((d) => d.settings.textSizeIndex = on ? 5 : 3),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Alto contraste'),
              value: settings.highContrast,
              onChanged: (on) => store.mutate((d) => d.settings.highContrast = on),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tamaño de letra'),
                  Slider(
                    value: settings.textSizeIndex.toDouble(),
                    min: 0,
                    max: (textScales.length - 1).toDouble(),
                    divisions: textScales.length - 1,
                    onChanged: (v) => store.mutate((d) => d.settings.textSizeIndex = v.round()),
                  ),
                ],
              ),
            ),
          ]),
          _section('Notificaciones', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notificaciones de recordatorio'),
              value: settings.pushEnabled,
              onChanged: (on) {
                store.mutate((d) => d.settings.pushEnabled = on);
                if (on) Notifications.requestPermission();
                store.rescheduleNotifications();
              },
            ),
          ]),
          _section('Cuenta', [
            _info('Nombre', user?.name ?? '-'),
            _info('Correo', user?.email ?? '-'),
            _info('Rol', user == null ? '-' : roleLabel(user.role)),
            if (user != null && user.isDoctor) ...[
              _info('Cédula profesional', user.license.isEmpty ? '-' : user.license),
              if (user.specialty.isNotEmpty) _info('Especialidad', user.specialty),
            ],
          ]),
          AppButton(
            'Cambiar mi contraseña',
            kind: BtnKind.secondary,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
          ),
          const SizedBox(height: 10),
          AppButton('Cerrar sesión', kind: BtnKind.danger, onPressed: () => _logout(context, store)),
        ],
      ),
    );
  }
}

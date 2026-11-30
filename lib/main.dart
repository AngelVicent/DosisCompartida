import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'screens/auth.dart';
import 'screens/doctor.dart';
import 'screens/family.dart';
import 'screens/invitations.dart' show AcceptInvitationScreen, SignupScreen;
import 'screens/medications.dart';
import 'screens/settings.dart';
import 'screens/today.dart';
import 'screens/voice.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_MX');
  await Notifications.init();
  final store = await AppStore.load();
  store.rescheduleNotifications();
  runApp(
    ChangeNotifierProvider.value(
      value: store,
      child: const CuidadoFamiliarApp(),
    ),
  );
}

class CuidadoFamiliarApp extends StatelessWidget {
  const CuidadoFamiliarApp({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return MaterialApp(
      title: 'Dosis Compartida',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(store.textScale)),
        child: child!,
      ),
      // Cada rol tiene su propia vista: el médico administra y los cuidadores registran.
      home: store.currentCaregiver == null
          ? const LoginScreen()
          : store.isDoctor
          ? const DoctorTabs()
          : const MainTabs(),

      // Enlace de invitación: cuidadofamiliar://app/invitacion?correo=...&codigo=...
      // Flutter entrega la ruta "/invitacion?..." al abrir la app desde el enlace.
      onGenerateRoute: (settings) {
        final raw = '${AppStore.linkScheme}://app${settings.name ?? ''}';
        final signup = parseSignupLink(raw);
        if (signup != null) {
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => SignupScreen(link: signup),
          );
        }
        final link = parseInvitationLink(raw);
        if (link == null) return null;
        return MaterialPageRoute(
          settings: settings,
          builder: (_) =>
              AcceptInvitationScreen(email: link.email, code: link.code),
        );
      },
      // Enlace dañado o incompleto: se avisa en lugar de fallar.
      onUnknownRoute: (settings) => MaterialPageRoute(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Enlace no válido')),
          body: const EmptyHint(
            'Este enlace no es una invitación válida o está incompleto. Pide que te la reenvíen.',
          ),
        ),
      ),
    );
  }
}

/// Vista del médico (administrador): expediente, recetas, historial y cuentas.
class DoctorTabs extends StatefulWidget {
  const DoctorTabs({super.key});

  @override
  State<DoctorTabs> createState() => _DoctorTabsState();
}

class _DoctorTabsState extends State<DoctorTabs> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          RecordScreen(),
          TreatmentScreen(),
          HistoryScreen(),
          CaregiversScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.assignment_ind_outlined),
            selectedIcon: Icon(Icons.assignment_ind),
            label: 'Paciente',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Recetas',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Historial',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Cuidadores',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}

/// Vista de los cuidadores: semana de dosis, inventario, notas de voz y familia.
class MainTabs extends StatefulWidget {
  const MainTabs({super.key});

  @override
  State<MainTabs> createState() => _MainTabsState();
}

class _MainTabsState extends State<MainTabs> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          TodayScreen(),
          MedicationsScreen(),
          VoiceScreen(),
          FamilyScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week),
            label: 'Semana',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication),
            label: 'Medicinas',
          ),
          NavigationDestination(
            icon: Icon(Icons.mic_none),
            selectedIcon: Icon(Icons.mic),
            label: 'Voz',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Familia',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}

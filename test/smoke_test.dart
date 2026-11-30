import 'dart:convert';
import 'dart:io';

import 'package:cuidado_familiar/main.dart';
import 'package:cuidado_familiar/models.dart';
import 'package:cuidado_familiar/screens/doctor.dart';
import 'package:cuidado_familiar/screens/voice.dart';
import 'package:cuidado_familiar/store.dart';
import 'package:cuidado_familiar/theme.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

class _FakePaths extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
  _FakePaths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
  @override
  Future<String?> getTemporaryPath() async => dir;
}

Future<AppStore> _freshStore() async {
  final tmp = Directory.systemTemp.createTempSync('cf_test');
  PathProviderPlatform.instance = _FakePaths(tmp.path);
  return AppStore.load();
}

/// Entra con el botón de la cuenta de demostración: médico, cuidador administrador (Ana) o cuidador (Luis).
Future<void> _login(WidgetTester tester, AppStore store, {String account = 'Usar cuenta del administrador'}) async {
  await tester.binding.setSurfaceSize(const Size(402, 874));
  await tester.pumpWidget(ChangeNotifierProvider.value(value: store, child: const CuidadoFamiliarApp()));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(account));
  await tester.pumpAndSettle();
  await tester.tap(find.text(account));
  await tester.pump();
  await tester.ensureVisible(find.text('Iniciar sesión'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Iniciar sesión'));
  await tester.pumpAndSettle();
}

/// Cierra la sesión como lo haría una persona: Ajustes > Cerrar sesión > confirmar.
Future<void> _logout(WidgetTester tester) async {
  await tester.tap(find.text('Ajustes').last);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Cerrar sesión', skipOffstage: false));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cerrar sesión'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cerrar sesión').last); // confirmar
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting('es_MX'));

  testWidgets('recorre las pantallas principales', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    // Losartán también a las 09:00 en fin de semana, para que las dos primeras dosis de hoy sean del
    // mismo medicamento sin importar el día en que corra la prueba.
    store.data.medications.firstWhere((m) => m.name == 'Losartán').schedules[1].weekdays = {1, 2, 3, 4, 5, 6, 7};
    await _login(tester, store);
    expect(find.text('Don Pepe · Semana'), findsOneWidget);
    expect(find.text('Verificar y registrar'), findsOneWidget);

    // Las indicaciones del medicamento se ven en la lista de dosis.
    expect(find.text('Antes de administrar'), findsOneWidget);
    expect(find.text('Tomar mucha agua'), findsWidgets); // en la tarjeta y en la fila de las 09:00

    // Flujo de 3 pasos sin foto.
    await tester.tap(find.text('Verificar y registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de administrar'), findsOneWidget); // también al verificar
    await tester.tap(find.text('Continuar sin foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, coincide'));
    await tester.pumpAndSettle();
    // La fecha ya no dice "Hoy": muestra día, mes, año y hora.
    expect(find.textContaining(RegExp(r'\d{4} · \d{2}:\d{2}')), findsOneWidget);
    expect(find.textContaining('Hoy '), findsNothing);
    await tester.tap(find.text('Registrar administración'));
    await tester.pumpAndSettle();
    expect(find.text('Administración registrada'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d{4} · \d{2}:\d{2}')), findsOneWidget);
    await tester.tap(find.text('Volver al inicio'));
    await tester.pumpAndSettle();

    // Segunda dosis del mismo medicamento: debe avisar de duplicidad.
    await tester.tap(find.text('Verificar y registrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar sin foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, coincide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar administración'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Posible duplicidad'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    for (final tab in ['Medicinas', 'Voz', 'Familia', 'Ajustes']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Familia').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historial y reporte'));
    await tester.pumpAndSettle();
    expect(find.text('Cumplimiento del periodo'), findsOneWidget);
    await tester.tap(find.text('30 días'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('la vista semanal muestra los 7 días con fecha exacta y se puede navegar', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await _login(tester, store);

    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    for (var i = 0; i < 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      expect(find.text(fmtLongDay(day)), findsOneWidget, reason: 'falta el día ${fmtLongDay(day)}');
    }
    expect(find.text('Hoy'), findsOneWidget); // marca del día actual

    // Semana siguiente: otros 7 días y opción de volver.
    await tester.tap(find.byTooltip('Semana siguiente'));
    await tester.pumpAndSettle();
    final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);
    expect(find.text(fmtLongDay(nextMonday)), findsOneWidget);
    expect(find.text('Volver a esta semana'), findsOneWidget);
    expect(find.text('Verificar y registrar'), findsNothing); // no se registran dosis futuras

    await tester.tap(find.text('Volver a esta semana'));
    await tester.pumpAndSettle();
    expect(find.text(fmtLongDay(monday)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el médico emite una receta con indicaciones y los cuidadores la ven', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await _login(tester, store, account: 'Usar cuenta del médico');

    // Vista del médico: expediente, sin la semana de los cuidadores.
    expect(find.text('Expediente · Don Pepe'), findsOneWidget);
    expect(find.text('Penicilina'), findsWidgets);
    expect(find.text('Semana'), findsNothing);

    await tester.tap(find.text('Recetas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Nueva receta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Diagnóstico'), 'Gastritis');
    await tester.pump();
    await tester.tap(find.text('+ Agregar medicamento'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Omeprazol');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Antes de dormir'));
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Omeprazol'), findsOneWidget);
    await tester.tap(find.text('Emitir'));
    await tester.pumpAndSettle();

    expect(find.text('Receta emitida.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // espera a que se oculte el aviso inferior
    await tester.pumpAndSettle();
    expect(store.data.prescriptions, hasLength(2));
    final receta = store.data.prescriptions.first;
    expect(receta.diagnosis, 'Gastritis');
    expect(receta.items.map((i) => i.name), containsAll(['Omeprazol', 'Losartán 50 mg', 'Metformina 850 mg']));
    final omeprazol = store.data.medications.firstWhere((m) => m.name == 'Omeprazol');
    expect(omeprazol.conditions, ['Antes de dormir']);
    expect(omeprazol.prescribedBy, 'Dra. Laura Méndez');

    // Detalle de la receta con opción de compartir en PDF.
    await tester.scrollUntilVisible(find.text('Gastritis'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Gastritis'));
    await tester.pumpAndSettle();
    expect(find.text('Receta médica'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Compartir receta (PDF)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    for (final tab in ['Historial', 'Cuidadores', 'Ajustes']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('Médico'), findsOneWidget); // rol en Ajustes
    await tester.tap(find.text('Cuidadores').last);
    await tester.pumpAndSettle();
    expect(find.text('Médico tratante'), findsOneWidget);
    await tester.ensureVisible(find.text('+ Crear enlace de registro', skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text('+ Crear enlace de registro'), findsOneWidget);
    expect(find.text('+ Invitar cuidador administrador'), findsNothing); // el médico solo usa el enlace
    expect(find.text('+ Invitar cuidador'), findsNothing); // a los cuidadores los invita el administrador
    expect(tester.takeException(), isNull);
  });

  testWidgets('el médico modifica la receta vigente y los cuidadores ven el aviso', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await _login(tester, store, account: 'Usar cuenta del médico');

    await tester.tap(find.text('Recetas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modificar receta vigente'));
    await tester.pumpAndSettle();
    expect(find.text('Modificar receta'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Diagnóstico'), 'Control de hipertensión');
    await tester.pump();

    // Cambiar la dosis de Metformina desde la receta.
    await tester.tap(find.text('Metformina 850 mg'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Más').first); // tabletas por dosis: 1 -> 2
    await tester.pump();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 tabletas'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Receta modificada.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // espera a que se oculte el aviso inferior
    await tester.pumpAndSettle();

    final metformina = store.data.medications.firstWhere((m) => m.name == 'Metformina');
    expect(metformina.unitsPerDose, 2);
    expect(store.data.prescriptions.first.diagnosis, 'Control de hipertensión');
    expect(store.data.prescriptions, hasLength(1)); // se modificó, no se creó otra

    // Un cuidador ve el aviso en su semana y la receta actualizada, sin poder modificarla.
    await _logout(tester);
    await _login(tester, store, account: 'Usar cuenta de cuidador');
    expect(find.text('Receta modificada'), findsOneWidget);
    await tester.tap(find.text('Receta modificada'));
    await tester.pumpAndSettle();
    expect(find.text('Control de hipertensión'), findsOneWidget);
    expect(find.textContaining('Modificada:'), findsOneWidget);
    expect(find.text('Modificar receta'), findsNothing);
    expect(find.textContaining('2 tabletas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'el administrador crea una invitación de un solo uso y la cuidadora pone sus datos',
    (tester) async {
      late AppStore store;
      await tester.runAsync(() async => store = await _freshStore());
      await _login(tester, store);

      await tester.tap(find.text('Familia').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Administrar cuidadores'));
      await tester.pumpAndSettle();
      expect(
        find.text('+ Invitar cuidador'),
        findsNothing,
      ); // el administrador también usa el enlace
      await tester.ensureVisible(
        find.text('+ Crear enlace de registro', skipOffstage: false),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Crear enlace de registro'));
      await tester.pumpAndSettle();
      expect(find.text('Crear enlace de registro'), findsNWidgets(2));
      expect(
        find.byType(SegmentedButton<UserRole>),
        findsNothing,
      ); // solo puede crear cuidadores
      expect(
        find.byType(StepperRow),
        findsNothing,
      ); // siempre es de una sola alta
      expect(find.textContaining('una sola alta'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(AppButton, 'Crear enlace de registro').last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Enlace de registro listo'), findsOneWidget);
      final link = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(link, startsWith('cuidadofamiliar://app/registro?'));
      expect(link, contains('usos=1'));
      await tester.ensureVisible(find.text('Listo', skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(
        store.data.caregivers.any((c) => c.email == 'marta@gmail.com'),
        isFalse,
      ); // aún no tiene cuenta

      // Marta abre el enlace y escribe su propio correo, nombre y contraseña.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await _logout(tester);
      final uri = Uri.parse(link);
      await tester.binding.handlePushRoute('${uri.path}?${uri.query}');
      await tester.pumpAndSettle();
      expect(find.text('Crear tu cuenta'), findsOneWidget);
      expect(
        find.textContaining('Enlace válido para cuidador'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Correo electrónico'),
        'marta@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Nombre completo'),
        'Marta Ruiz',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Crea tu contraseña'),
        'marta2026',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Repite la contraseña'),
        'marta2026',
      );
      await tester.tap(find.text('Crear mi cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Don Pepe · Semana'), findsOneWidget);
      expect(store.currentCaregiver!.email, 'marta@gmail.com');
      expect(store.currentCaregiver!.role, UserRole.caregiver);
      expect(store.data.signupLinkUses[parseSignupLink(link)!.id], 1);
      expect(
        store.checkSignupLink(parseSignupLink(link)!),
        contains('altas permitido'),
      ); // ya no sirve otra vez

      // Como cuidadora ve al equipo, pero no puede invitar ni autorizar pagos.
      await tester.tap(find.text('Familia').last);
      await tester.pumpAndSettle();
      expect(find.text('Administrar cuidadores'), findsNothing);
      await tester.tap(find.text('Equipo de cuidado'));
      await tester.pumpAndSettle();
      expect(find.text('Marta Ruiz (tú)'), findsOneWidget);
      expect(find.text('+ Invitar cuidador'), findsNothing);
      expect(find.text('+ Crear enlace de registro'), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medicinas').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reposiciones'));
      await tester.pumpAndSettle();
      expect(
        find.text('Espera la autorización del cuidador administrador.'),
        findsOneWidget,
      );
      expect(find.text('Autorizar y pagar con PayPal'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('los cuidadores no recetan: ven la receta, llevan el inventario y pagan la reposición', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await _login(tester, store);

    await tester.tap(find.text('Medicinas').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Agregar medicamento'), findsNothing);
    expect(find.textContaining('Recetado por Dra. Laura Méndez'), findsWidgets);

    // La receta se ve en modo lectura; solo el inventario es editable.
    await tester.ensureVisible(find.text('Receta e inventario', skipOffstage: false).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Receta e inventario').first);
    await tester.pumpAndSettle();
    expect(find.text('Receta del médico'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nombre'), findsNothing);
    expect(find.textContaining('Solo el médico puede cambiar'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    // Reposición automática pendiente de autorización.
    await tester.tap(find.byTooltip('Reposiciones'));
    await tester.pumpAndSettle();
    expect(find.text('Pendiente de autorización'), findsOneWidget);
    await tester.tap(find.text('Autorizar y pagar con PayPal'));
    await tester.pumpAndSettle();

    // El único método es PayPal, y sin cuenta de la farmacia no se puede autorizar.
    expect(find.text('PayPal (único método disponible)'), findsOneWidget);
    expect(find.text('Falta la cuenta de PayPal de la farmacia'), findsOneWidget);
    final authorize = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Autorizar y pagar con PayPal'));
    expect(authorize.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la vista del paciente muestra el aviso de próximamente', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await tester.binding.setSurfaceSize(const Size(402, 874));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: store, child: const CuidadoFamiliarApp()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Soy el paciente', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soy el paciente'));
    await tester.pumpAndSettle();
    expect(find.text('Vista del paciente'), findsOneWidget);
    expect(find.text('Próximamente'), findsOneWidget);
    expect(find.textContaining('Alexa'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guardar la descripción de una nota de voz no rompe la app', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    store.login('ana@correo.com', 'cuidado123');
    final note = store.addNote('prueba.m4a', const Duration(seconds: 5));

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  final text = await showDialog<String>(context: context, builder: (_) => const NoteCommentDialog());
                  if (text != null) store.setNoteText(note.id, text); // reconstruye la app al cerrar
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dolor de rodilla');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(store.data.notes.first.text, 'Dolor de rodilla');

    // La nota muestra la fecha completa, no "Hoy".
    expect(fmtDateTime(note.date), matches(RegExp(r'\d{4} · \d{2}:\d{2}')));
  });

  test('reposición automática: solo el cuidador administrador la autoriza y la paga', () async {
    final store = await _freshStore();

    // Losartán (5 de umbral 10) genera la solicitud sola al arrancar.
    expect(store.openRefills, hasLength(1));
    final r = store.openRefills.first;
    expect(r.status, RefillStatus.pending);
    expect(r.quantity, 25);
    expect(r.amount, 25 * 4.5);

    // Sin sesión no se puede autorizar.
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 112.5), isNotNull);

    // El médico no paga reposiciones.
    expect(store.login('medico@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 112.5), isNotNull);
    store.logout();

    // Un cuidador tampoco.
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 112.5), contains('administrador'));
    store.logout();

    // El cuidador administrador sí, pero sin cuenta de PayPal de la farmacia, todavía no.
    expect(store.login('ana@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 112.5), contains('PayPal'));

    store.mutate((d) => d.pharmacy.paypalHandle = 'farmaciaprueba');
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 0), isNotNull); // monto inválido
    expect(store.authorizeRefill(r.id, quantity: 25, amount: 112.5), isNull);
    expect(store.paypalUri(r).toString(), 'https://www.paypal.com/paypalme/farmaciaprueba/112.50MXN');

    // Confirmar el pago también es del administrador; enviar el pedido y recibirlo, de cualquier cuidador.
    store.logout();
    store.login('luis@correo.com', 'cuidado123');
    expect(store.markRefillPaid(r.id), isNotNull);
    store.logout();
    store.login('ana@correo.com', 'cuidado123');
    expect(store.markRefillPaid(r.id), isNull);
    store.logout();
    store.login('luis@correo.com', 'cuidado123');
    store.markRefillOrdered(r.id);
    expect(r.status, RefillStatus.ordered);

    final med = store.data.medications.firstWhere((m) => m.id == r.medicationId);
    final before = med.stock;
    store.markRefillReceived(r.id, 25);
    expect(med.stock, before + 25);
    expect(store.openRefills, isEmpty);
  });

  test('una reposición rechazada no se vuelve a pedir al instante', () async {
    final store = await _freshStore();
    store.login('ana@correo.com', 'cuidado123');
    final r = store.openRefills.first;
    expect(store.rejectRefill(r.id), isNull);
    expect(store.openRefills, isEmpty);

    // Aunque siga bajo el umbral, no se crea otra solicitud en 24 horas.
    final med = store.data.medications.firstWhere((m) => m.id == r.medicationId);
    expect(
      store.updateInventory(
        med.id,
        stock: med.stock,
        threshold: med.threshold,
        capacity: med.capacity,
        unitPrice: med.unitPrice,
      ),
      isNull,
    );
    expect(store.openRefills, isEmpty);

    // Pero sí se puede pedir a mano.
    store.requestRefill(med);
    expect(store.openRefills, hasLength(1));
  });

  test('solo el médico receta y edita el expediente', () async {
    final store = await _freshStore();
    final losartan = store.data.medications.firstWhere((m) => m.name == 'Losartán');
    Medication omeprazol() => Medication(
      id: newId(),
      name: 'Omeprazol',
      strength: '20 mg',
      unitsPerDose: 1,
      stock: 14,
      threshold: 3,
      capacity: 14,
      createdAt: DateTime.now(),
      schedules: [
        DoseSchedule(id: newId(), minutes: 1320, weekdays: {1, 2, 3, 4, 5, 6, 7}),
      ],
    )..setTreatmentDays(7);

    // Ningún cuidador (ni el administrador) receta.
    store.login('ana@correo.com', 'cuidado123');
    expect(store.addPrescription(diagnosis: 'Gastritis', newMedications: [omeprazol()]), isNotNull);
    expect(store.updatePatient(store.data.patient.copy()..bloodType = 'A+'), isNotNull);
    store.logout();

    // Un cuidador no puede recetar, editar el expediente, escribir notas ni crear cuentas.
    store.login('luis@correo.com', 'cuidado123');
    expect(store.addPrescription(diagnosis: 'Gastritis', newMedications: [omeprazol()]), isNotNull);
    expect(store.upsertMedication(losartan.copy()..unitsPerDose = 2), isNotNull);
    expect(store.suspendMedication(losartan.id), isNotNull);
    expect(store.updatePatient(store.data.patient.copy()..bloodType = 'A+'), isNotNull);
    expect(store.addClinicalNote(reason: 'Control'), isNotNull);
    expect(
      store.upsertCaregiver(Caregiver(id: newId(), name: 'X', email: 'x@correo.com', passwordHash: '')),
      isNotNull,
    );
    expect(store.data.prescriptions, hasLength(1));
    store.logout();

    // El médico sí.
    store.login('medico@correo.com', 'cuidado123');
    expect(store.addPrescription(diagnosis: '', newMedications: [omeprazol()]), isNotNull); // falta diagnóstico
    expect(
      store.addPrescription(diagnosis: 'Gastritis', newMedications: [omeprazol()], suspendIds: {losartan.id}),
      isNull,
    );
    final receta = store.data.prescriptions.first;
    expect(receta.doctorLicense, '12345678');
    expect(receta.suspended, ['Losartán 50 mg']);
    expect(receta.items.where((i) => i.isNew).map((i) => i.name), ['Omeprazol 20 mg']);
    expect(receta.items.where((i) => !i.isNew).map((i) => i.name), ['Metformina 850 mg']);

    // El suspendido deja de aparecer en los días siguientes, pero su historial se conserva.
    expect(store.activeMedications.map((m) => m.name), unorderedEquals(['Metformina', 'Omeprazol']));
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(store.slotsOn(tomorrow).any((s) => s.med.name == 'Losartán'), isFalse);
    expect(store.data.logs.any((l) => l.medicationId == losartan.id), isTrue);
    expect(store.openRefills.where((r) => r.medicationId == losartan.id && r.status == RefillStatus.pending), isEmpty);

    // Tratamiento de 7 días: se toma hoy (si aún no pasó la hora) y deja de aparecer después.
    final ome = store.data.medications.firstWhere((m) => m.name == 'Omeprazol');
    expect(ome.treatmentDays, 7);
    expect(store.slotsOn(tomorrow).any((s) => s.med.id == ome.id), isTrue);
    expect(store.slotsOn(DateTime.now().add(const Duration(days: 8))).any((s) => s.med.id == ome.id), isFalse);

    expect(store.updatePatient(store.data.patient.copy()..bloodType = 'A+'), isNull);
    expect(store.data.patient.bloodType, 'A+');
    expect(store.addClinicalNote(reason: 'Control', bloodPressure: '130/80'), isNull);
    expect(store.data.clinicalNotes.first.vitals, ['TA 130/80']);

    // No se puede quedar la app sin médico.
    final me = store.currentCaregiver!;
    expect(store.upsertCaregiver(me.copy()..role = UserRole.caregiverAdmin), contains('médico'));
  });

  test('modificar la receta vigente actualiza los medicamentos sin tocar el inventario', () async {
    final store = await _freshStore();
    final p = store.data.prescriptions.first;
    final metformina = store.data.medications.firstWhere((m) => m.name == 'Metformina');
    final losartan = store.data.medications.firstWhere((m) => m.name == 'Losartán');
    final stockBefore = metformina.stock;

    // Un cuidador (aunque sea administrador) no puede modificarla.
    store.login('ana@correo.com', 'cuidado123');
    expect(store.canEditPrescription(p), isFalse);
    expect(store.updatePrescription(p.id, diagnosis: 'X'), isNotNull);
    store.logout();

    store.login('medico@correo.com', 'cuidado123');
    expect(store.canEditPrescription(p), isTrue);
    expect(store.updatePrescription(p.id, diagnosis: ' '), isNotNull); // sin diagnóstico
    expect(
      store.updatePrescription(p.id, diagnosis: 'X', removeIds: {losartan.id, metformina.id}),
      contains('al menos un medicamento'),
    );

    final edited = metformina.copy()
      ..unitsPerDose = 2
      ..conditions = ['Con alimentos']
      ..stock = 999; // el inventario no se cambia desde la receta
    edited.schedules.add(DoseSchedule(id: newId(), minutes: 1200, weekdays: {1, 2, 3, 4, 5, 6, 7}));
    final omeprazol = Medication(
      id: newId(),
      name: 'Omeprazol',
      strength: '20 mg',
      unitsPerDose: 1,
      stock: 14,
      threshold: 3,
      capacity: 14,
      createdAt: DateTime.now(),
      schedules: [
        DoseSchedule(id: newId(), minutes: 1320, weekdays: {1, 2, 3, 4, 5, 6, 7}),
      ],
    );
    expect(
      store.updatePrescription(
        p.id,
        diagnosis: 'Hipertensión y diabetes en control',
        instructions: 'Cita en 15 días',
        edited: [edited],
        added: [omeprazol],
        removeIds: {losartan.id},
      ),
      isNull,
    );

    final updated = store.data.prescriptions.first;
    expect(store.data.prescriptions, hasLength(1));
    expect(updated.id, p.id);
    expect(updated.createdAt, p.createdAt);
    expect(updated.wasModified, isTrue);
    expect(updated.updatedBy, 'Dra. Laura Méndez');
    expect(updated.instructions, 'Cita en 15 días');
    expect(updated.suspended, ['Losartán 50 mg']);
    expect(updated.items.map((i) => i.name), ['Metformina 850 mg', 'Omeprazol 20 mg']);
    expect(updated.items.first.dose, '2 tabletas');

    // Los cuidadores lo ven en sus medicamentos y en su semana.
    expect(metformina.unitsPerDose, 2);
    expect(metformina.conditions, ['Con alimentos']);
    expect(metformina.stock, stockBefore);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final slots = store.slotsOn(tomorrow);
    expect(slots.where((s) => s.med.id == metformina.id), hasLength(2));
    expect(slots.any((s) => s.med.id == losartan.id), isFalse);
    expect(slots.any((s) => s.med.name == 'Omeprazol'), isTrue);

    // Al emitir una receta nueva, la anterior queda como historial y ya no se modifica.
    expect(store.addPrescription(diagnosis: 'Control mensual'), isNull);
    expect(store.canEditPrescription(updated), isFalse);
    expect(store.updatePrescription(updated.id, diagnosis: 'Otro'), contains('vigente'));
  });

  test('invitaciones: solo el administrador invita cuidadores; el médico usa el enlace de registro', () async {
    final store = await _freshStore();
    final doctor = store.data.caregivers.firstWhere((c) => c.isDoctor);
    final luis = store.data.caregivers.firstWhere(
      (c) => c.email == 'luis@correo.com',
    );
    final sofia = store.data.caregivers.firstWhere(
      (c) => c.email == 'sofia@correo.com',
    );

    // Sin sesión nadie invita.
    expect(
      store.createInvitation('x@gmail.com', UserRole.caregiver).error,
      isNotNull,
    );

    // El médico ya no invita por correo: solo crea enlaces de registro.
    store.login('medico@correo.com', 'cuidado123');
    expect(
      store.createInvitation('cuidador2@correo.com', UserRole.caregiver).error,
      isNotNull,
    );
    expect(
      store
          .createInvitation('admin2@correo.com', UserRole.caregiverAdmin)
          .error,
      isNotNull,
    );
    expect(
      store.createSignupLink(UserRole.caregiverAdmin, maxUses: 1).error,
      isNull,
    );
    expect(store.canManageAccount(luis), isFalse);
    expect(store.promoteToCaregiverAdmin(luis.id), isNull);
    store.logout();

    // Administrador: invita cuidadores, no administradores ni médicos.
    store.login('ana@correo.com', 'cuidado123');
    expect(
      store.createInvitation('medico2@correo.com', UserRole.doctor).error,
      isNotNull,
    );
    expect(
      store
          .createInvitation('admin3@correo.com', UserRole.caregiverAdmin)
          .error,
      isNotNull,
    );
    expect(
      store.createInvitation('ana@correo.com', UserRole.caregiver).error,
      contains('Ya existe'),
    );
    final invCare = store.createInvitation(
      'pedro@gmail.com',
      UserRole.caregiver,
      shiftStart: 600,
      shiftEnd: 900,
    );
    expect(invCare.error, isNull);
    final resent = store.resendInvitation(invCare.invitation!.id);
    expect(resent.code, isNot(invCare.code)); // código nuevo

    // Nadie cambia el correo ni la contraseña de otra persona, ni crea cuentas sin invitación.
    final sofiaHash = sofia.passwordHash;
    expect(
      store.upsertCaregiver(
        sofia.copy()
          ..passwordHash = 'otra'
          ..email = 'otra@correo.com'
          ..shiftStart = 600
          ..shiftEnd = 900,
      ),
      isNull,
    );
    final sofiaNow = store.data.caregivers.firstWhere((c) => c.id == sofia.id);
    expect(sofiaNow.passwordHash, sofiaHash);
    expect(sofiaNow.email, 'sofia@correo.com');
    expect(sofiaNow.shiftStart, 600);
    expect(
      store.upsertCaregiver(sofia.copy()..role = UserRole.caregiverAdmin),
      isNotNull,
    ); // no puede ascender
    expect(
      store.upsertCaregiver(doctor.copy()..name = 'Otro nombre'),
      isNotNull,
    );
    expect(
      store.upsertCaregiver(
        Caregiver(
          id: newId(),
          name: 'Nueva',
          email: 'n@correo.com',
          passwordHash: 'x',
        ),
      ),
      contains('invitación'),
    );
    expect(
      store.deactivateCaregiver(luis.id),
      isNotNull,
    ); // ya es administrador: lo gestiona el médico
    store.logout();

    // El código anterior al reenvío no sirve y 5 intentos fallidos bloquean la invitación.
    expect(
      store.checkInvitation('pedro@gmail.com', invCare.code!).error,
      isNotNull,
    );
    for (var i = 0; i < 4; i++) {
      store.checkInvitation('pedro@gmail.com', 'ZZZZZZZZ');
    }
    expect(
      store.checkInvitation('pedro@gmail.com', resent.code!).error,
      contains('Demasiados intentos'),
    );

    // Reenviarla la desbloquea; la cuenta toma el turno que puso el administrador.
    store.login('ana@correo.com', 'cuidado123');
    final third = store.resendInvitation(invCare.invitation!.id);
    store.logout();
    expect(
      store.acceptInvitation(
        email: 'pedro@gmail.com',
        code: third.code!,
        name: 'Pedro Gómez',
        password: 'pedro2026',
        confirm: 'pedro2026',
      ),
      isNull,
    );
    expect(store.currentCaregiver!.role, UserRole.caregiver);
    expect(store.currentCaregiver!.shiftStart, 600);
    expect(
      store.createInvitation('otra@gmail.com', UserRole.caregiver).error,
      isNotNull,
    ); // un cuidador no invita
  });

  test('una invitación vencida o cancelada ya no sirve', () async {
    final store = await _freshStore();
    store.login('ana@correo.com', 'cuidado123');
    final a = store.createInvitation('a@gmail.com', UserRole.caregiver);
    final b = store.createInvitation('b@gmail.com', UserRole.caregiver);
    a.invitation!.expiresAt = DateTime.now().subtract(const Duration(minutes: 1));
    expect(store.revokeInvitation(b.invitation!.id), isNull);
    store.logout();
    expect(store.checkInvitation('a@gmail.com', a.code!).error, contains('venció'));
    expect(store.checkInvitation('b@gmail.com', b.code!).error, isNotNull);
  });

  test('enlace de invitación: se arma y se lee igual; los enlaces dañados no sirven', () async {
    final store = await _freshStore();
    store.login('ana@correo.com', 'cuidado123');
    final r = store.createInvitation('Pedro@Gmail.com', UserRole.caregiver);
    final link = store.invitationLink(r.invitation!, r.code!).toString();
    expect(link, startsWith('cuidadofamiliar://app/invitacion?'));
    expect(store.invitationMessage(r.invitation!, r.code!), contains(link));
    final parsed = parseInvitationLink('  $link  ');
    expect(parsed?.email, 'pedro@gmail.com');
    expect(parsed?.code, r.code);
    expect(parseInvitationLink('cuidadofamiliar://app/invitacion?correo=pedro@gmail.com'), isNull);
    expect(parseInvitationLink('https://ejemplo.com/otra?correo=a@b.com&codigo=ABCD2345'), isNull);
    expect(parseInvitationLink('hola'), isNull);
  });

  testWidgets('un enlace dañado muestra un aviso en lugar de fallar', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await tester.binding.setSurfaceSize(const Size(402, 874));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: store, child: const CuidadoFamiliarApp()));
    await tester.pumpAndSettle();
    await tester.binding.handlePushRoute('/invitacion?correo=x');
    await tester.pumpAndSettle();
    expect(find.text('Enlace no válido'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('cada quien cambia su propia contraseña', () async {
    final store = await _freshStore();
    store.login('luis@correo.com', 'cuidado123');
    expect(store.changePassword('equivocada1', 'luis2026', 'luis2026'), contains('actual'));
    expect(store.changePassword('cuidado123', 'abc', 'abc'), contains('8 caracteres'));
    expect(store.changePassword('cuidado123', 'luis2026', 'luis2027'), contains('no coinciden'));
    expect(store.changePassword('cuidado123', 'cuidado123', 'cuidado123'), contains('distinta'));
    expect(store.changePassword('cuidado123', 'luis2026', 'luis2026'), isNull);
    store.logout();
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.invalid);
    expect(store.login('luis@correo.com', 'luis2026').result, LoginResult.ok);
  });

  test('datos de la versión anterior: el administrador pasa a cuidador administrador y se agrega un médico', () async {
    final seed = (await _freshStore()).data.toJson();
    final old = jsonDecode(jsonEncode(seed)) as Map<String, dynamic>;
    old['caregivers'] = [
      for (final c in (old['caregivers'] as List).cast<Map<String, dynamic>>())
        if (c['role'] != 'doctor')
          {...c}
            ..remove('role')
            ..['isAdmin'] = c['email'] == 'ana@correo.com',
    ];
    old.remove('prescriptions');
    old.remove('clinicalNotes');

    final dir = Directory.systemTemp.createTempSync('cf_old');
    File('${dir.path}/datos.json').writeAsStringSync(jsonEncode(old));
    PathProviderPlatform.instance = _FakePaths(dir.path);
    final store = await AppStore.load();

    expect(store.data.caregivers.where((c) => c.isDoctor), hasLength(1));
    expect(store.data.caregivers.firstWhere((c) => c.email == 'ana@correo.com').role, UserRole.caregiverAdmin);
    expect(store.data.caregivers.firstWhere((c) => c.email == 'luis@correo.com').role, UserRole.caregiver);
    expect(store.data.prescriptions, isEmpty);
    expect(store.login('medico@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.isDoctor, isTrue);
  });

  test('la receta se genera en PDF con acentos', () async {
    final store = await _freshStore();
    final pdf = await buildPrescriptionPdf(store.data.prescriptions.first, store.data.patient);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, greaterThan(1000));

    // Comillas y guiones tipográficos (teclado del iPhone) o emojis no deben romper el PDF.
    store.login('medico@correo.com', 'cuidado123');
    expect(
      store.addPrescription(
        diagnosis: 'Gastritis \u2013 control',
        instructions: 'Tomar \u201Cen ayunas\u201D\u2026 \u{1F48A}',
      ),
      isNull,
    );
    final typed = await buildPrescriptionPdf(store.data.prescriptions.first, store.data.patient);
    expect(String.fromCharCodes(typed.take(5)), '%PDF-');
    expect(pdfSafe('\u201Cen ayunas\u201D \u2013 Méndez \u{1F48A}'), '"en ayunas" - Méndez ?');
  });

  test('usuario de PayPal.me', () {
    expect(parsePayPalHandle('farmacia123'), 'farmacia123');
    expect(parsePayPalHandle('https://www.paypal.me/farmacia123/20MXN'), 'farmacia123');
    expect(parsePayPalHandle('paypal.com/paypalme/farmacia123'), 'farmacia123');
    expect(parsePayPalHandle('@farmacia123'), 'farmacia123');
    expect(parsePayPalHandle(''), '');
    expect(parsePayPalHandle('no es valido!'), isNull);
  });

  test('enlace genérico: solo el médico lo crea, la firma protege el rol y el límite se respeta', () async {
    final store = await _freshStore();
    expect(
      store.createSignupLink(UserRole.caregiverAdmin).error,
      contains('Solo el médico'),
    );

    store.login('medico@correo.com', 'cuidado123');
    expect(store.createSignupLink(UserRole.caregiver).error, isNotNull);
    expect(
      store.createSignupLink(UserRole.doctor, maxUses: 0).error,
      contains('entre 1 y 50'),
    );
    final result = store.createSignupLink(UserRole.caregiverAdmin, maxUses: 2);
    expect(result.error, isNull);
    final link = result.link!;
    final uri = store.signupUri(link).toString();
    expect(uri, startsWith('cuidadofamiliar://app/registro?'));
    expect(store.signupMessage(link), contains(uri));
    expect(jsonEncode(store.data.toJson()), isNot(contains(link.nonce)));

    final parsed = parseSignupLink('  $uri  ');
    expect(parsed?.role, UserRole.caregiverAdmin);
    expect(parsed?.maxUses, 2);
    expect(parsed?.signature, link.signature);
    expect(parseSignupLink(uri.replaceFirst('firma=', 'firma=0')), isNull);
    expect(parseSignupLink(uri.replaceFirst('registro', 'invitacion')), isNull);
    expect(parseInvitationLink(uri), isNull);
    expect(
      store.checkSignupLink(
        SignupLink(
          role: UserRole.doctor,
          invitedBy: link.invitedBy,
          expiresAt: link.expiresAt,
          maxUses: link.maxUses,
          nonce: link.nonce,
          signature: link.signature,
        ),
      ),
      contains('modificado'),
    );

    store.logout();
    expect(store.checkSignupLink(link), isNull);
    String? accept(
      String email,
      String name,
      String password, [
      String? confirm,
    ]) => store.acceptSignupLink(
      link: link,
      email: email,
      name: name,
      password: password,
      confirm: confirm ?? password,
    );
    expect(
      accept('sin-arroba', 'Nueva Admin', 'admin2026'),
      contains('correo válido'),
    );
    expect(
      accept('nueva@gmail.com', '', 'admin2026'),
      contains('nombre completo'),
    );
    expect(
      accept('nueva@gmail.com', 'Nueva Admin', 'corta1'),
      contains('8 caracteres'),
    );
    expect(
      accept('nueva@gmail.com', 'Nueva Admin', 'admin2026', 'otra2026'),
      contains('no coinciden'),
    );
    expect(accept(' NUEVA@GMAIL.COM ', 'Nueva Admin', 'admin2026'), isNull);
    expect(store.currentCaregiver!.role, UserRole.caregiverAdmin);
    expect(store.currentCaregiver!.email, 'nueva@gmail.com');
    expect(store.data.signupLinkUses[link.id], 1);
    store.logout();

    expect(accept('otra@gmail.com', 'Otra Admin', 'otra2026'), isNull);
    expect(store.data.signupLinkUses[link.id], 2);
    store.logout();
    expect(store.checkSignupLink(link), contains('altas permitido'));
    expect(
      accept('tercera@gmail.com', 'Tercera Admin', 'tercera2026'),
      contains('altas permitido'),
    );
    expect(
      store.data.caregivers.where((c) => c.email.endsWith('@gmail.com')).length,
      2,
    );

    final copy = AppData.fromJson(jsonDecode(jsonEncode(store.data.toJson())));
    expect(copy.signupLinkUses[link.id], 2);
  });

  test('enlace genérico: el administrador crea una invitación de un solo uso para cuidadores', () async {
    final store = await _freshStore();
    store.login('ana@correo.com', 'cuidado123');
    expect(store.createSignupLink(UserRole.caregiverAdmin).error, isNotNull);
    expect(store.createSignupLink(UserRole.doctor).error, isNotNull);
    final result = store.createSignupLink(UserRole.caregiver, maxUses: 5);
    expect(result.error, isNull);
    final link = result.link!;
    expect(link.role, UserRole.caregiver);
    expect(
      link.maxUses,
      1,
    ); // el administrador solo crea enlaces de una sola alta
    final uri = store.signupUri(link).toString();
    expect(uri, contains('usos=1'));
    expect(parseSignupLink(uri)?.role, UserRole.caregiver);
    store.logout();

    expect(
      store.acceptSignupLink(
        link: link,
        email: 'cuidador@gmail.com',
        name: 'Cuidador Nuevo',
        password: 'cuidador2026',
        confirm: 'cuidador2026',
      ),
      isNull,
    );
    expect(store.currentCaregiver!.role, UserRole.caregiver);
    expect(store.data.signupLinkUses[link.id], 1);
    store.logout();
    expect(
      store.acceptSignupLink(
        link: link,
        email: 'otro@gmail.com',
        name: 'Otro Cuidador',
        password: 'otro2026',
        confirm: 'otro2026',
      ),
      contains('altas permitido'),
    );

    store.login('sofia@correo.com', 'cuidado123');
    expect(store.createSignupLink(UserRole.caregiver).error, isNotNull);
  });

  test('enlace genérico: vence y exige cédula si crea un médico', () async {
    final store = await _freshStore();
    store.login('medico@correo.com', 'cuidado123');
    final link = store.createSignupLink(UserRole.doctor, maxUses: 1).link!;
    store.logout();

    String signature(SignupLink l) => sha256
        .convert(
          utf8.encode(
            'registro|${l.role.name}|${l.expiresAt.millisecondsSinceEpoch}|${l.maxUses}|${l.invitedBy}|${l.nonce}|'
            'dosis-compartida-registro-v1',
          ),
        )
        .toString();
    final expired = SignupLink(
      role: link.role,
      invitedBy: link.invitedBy,
      expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      maxUses: link.maxUses,
      nonce: link.nonce,
      signature: '',
    );
    final expiredSigned = SignupLink(
      role: expired.role,
      invitedBy: expired.invitedBy,
      expiresAt: expired.expiresAt,
      maxUses: expired.maxUses,
      nonce: expired.nonce,
      signature: signature(expired),
    );
    expect(store.checkSignupLink(expiredSigned), contains('venció'));

    expect(
      store.acceptSignupLink(
        link: link,
        email: 'doctor2@gmail.com',
        name: 'Dr. Nuevo',
        password: 'doctor2026',
        confirm: 'doctor2026',
      ),
      contains('cédula'),
    );
    expect(
      store.acceptSignupLink(
        link: link,
        email: 'doctor2@gmail.com',
        name: 'Dr. Nuevo',
        password: 'doctor2026',
        confirm: 'doctor2026',
        license: '98765432',
        specialty: 'Geriatría',
      ),
      isNull,
    );
    expect(store.currentCaregiver!.role, UserRole.doctor);
    expect(store.currentCaregiver!.license, '98765432');
    expect(store.currentCaregiver!.specialty, 'Geriatría');
  });

  testWidgets(
    'el médico crea un enlace de registro y la persona se da de alta desde él',
    (tester) async {
      late AppStore store;
      await tester.runAsync(() async => store = await _freshStore());
      await _login(tester, store, account: 'Usar cuenta del médico');

      await tester.tap(find.text('Cuidadores').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('+ Crear enlace de registro', skipOffstage: false),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Crear enlace de registro'));
      await tester.pumpAndSettle();
      expect(find.text('Crear enlace de registro'), findsNWidgets(2));
      expect(find.byType(SegmentedButton<UserRole>), findsOneWidget);
      expect(
        find.widgetWithText(StepperRow, 'Altas permitidas: 5'),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(AppButton, 'Crear enlace de registro').last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Enlace de registro listo'), findsOneWidget);
      final link = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(link, startsWith('cuidadofamiliar://app/registro?'));
      await tester.ensureVisible(find.text('Listo', skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(
        store.data.caregivers.any((c) => c.email == 'nueva@gmail.com'),
        isFalse,
      );

      await _logout(tester);
      final uri = Uri.parse(link);
      await tester.binding.handlePushRoute('${uri.path}?${uri.query}');
      await tester.pumpAndSettle();
      expect(find.text('Crear tu cuenta'), findsOneWidget);
      expect(
        find.textContaining('Enlace válido para cuidador administrador'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Correo electrónico'),
        'nueva@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Nombre completo'),
        'Nueva Admin',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Crea tu contraseña'),
        'nueva2026',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Repite la contraseña'),
        'nueva2026',
      );
      await tester.tap(find.text('Crear mi cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Don Pepe · Semana'), findsOneWidget);
      expect(store.currentCaregiver!.email, 'nueva@gmail.com');
      expect(store.currentCaregiver!.role, UserRole.caregiverAdmin);
      expect(store.data.signupLinkUses[parseSignupLink(link)!.id], 1);
      expect(tester.takeException(), isNull);
    },
  );
}

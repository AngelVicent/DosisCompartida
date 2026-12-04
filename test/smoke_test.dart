import 'dart:convert';
import 'dart:io';

import 'package:cuidado_familiar/main.dart';
import 'package:cuidado_familiar/models.dart';
import 'package:cuidado_familiar/screens/doctor.dart';
import 'package:cuidado_familiar/screens/voice.dart';
import 'package:cuidado_familiar/store.dart';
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
    await tester.ensureVisible(find.text('+ Invitar cuidador administrador', skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text('+ Invitar cuidador administrador'), findsOneWidget);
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

  testWidgets('el administrador comparte un enlace y la cuidadora crea su propia contraseña', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    await _login(tester, store);

    await tester.tap(find.text('Familia').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administrar cuidadores'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Invitar cuidador'));
    await tester.pumpAndSettle();
    expect(find.text('Invitar cuidador'), findsOneWidget);
    expect(find.byType(SegmentedButton<UserRole>), findsNothing); // solo puede invitar cuidadores
    expect(find.textContaining('Contraseña'), findsNothing); // quien invita no pone contraseña
    await tester.enterText(find.byType(TextField), 'marta@gmail.com');
    await tester.pump();
    await tester.tap(find.text('Crear enlace de invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Invitación lista'), findsOneWidget);
    expect(find.text('Compartir enlace'), findsOneWidget);
    expect(find.text('Enviar por correo'), findsNothing); // ya no se envía por correo
    final link = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    expect(link, startsWith('cuidadofamiliar://app/invitacion?'));
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Invitaciones pendientes'), findsOneWidget);
    expect(find.text('marta@gmail.com'), findsOneWidget);
    expect(store.data.caregivers.any((c) => c.email == 'marta@gmail.com'), isFalse); // aún no tiene cuenta

    // Marta toca el enlace: la app se abre en «Crear tu cuenta» con la invitación ya validada.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await _logout(tester);
    final uri = Uri.parse(link);
    await tester.binding.handlePushRoute('${uri.path}?${uri.query}');
    await tester.pumpAndSettle();
    expect(find.text('Crear tu cuenta'), findsOneWidget);
    expect(find.textContaining('Invitación válida para marta@gmail.com'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre completo'), 'Marta Ruiz');
    await tester.enterText(find.widgetWithText(TextField, 'Crea tu contraseña'), 'Zorro#2026');
    await tester.enterText(find.widgetWithText(TextField, 'Repite la contraseña'), 'Zorro#2026');
    await tester.tap(find.text('Crear mi cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Don Pepe · Semana'), findsOneWidget);
    expect(store.currentCaregiver!.email, 'marta@gmail.com');
    expect(store.currentCaregiver!.role, UserRole.caregiver);

    // Como cuidadora ve al equipo, pero no puede invitar ni autorizar pagos.
    await tester.tap(find.text('Familia').last);
    await tester.pumpAndSettle();
    expect(find.text('Administrar cuidadores'), findsNothing);
    await tester.tap(find.text('Equipo de cuidado'));
    await tester.pumpAndSettle();
    expect(find.text('Marta Ruiz (tú)'), findsOneWidget);
    expect(find.text('+ Invitar cuidador'), findsNothing);
    expect(find.text('+ Invitar cuidador administrador'), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicinas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reposiciones'));
    await tester.pumpAndSettle();
    expect(find.text('Espera la autorización del cuidador administrador.'), findsOneWidget);
    expect(find.text('Autorizar y pagar con PayPal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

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

  test('invitaciones: el médico invita administradores y el administrador invita cuidadores', () async {
    final store = await _freshStore();
    final doctor = store.data.caregivers.firstWhere((c) => c.isDoctor);
    final luis = store.data.caregivers.firstWhere((c) => c.email == 'luis@correo.com');
    final sofia = store.data.caregivers.firstWhere((c) => c.email == 'sofia@correo.com');

    // Sin sesión nadie invita.
    expect(store.createInvitation('x@gmail.com', UserRole.caregiver).error, isNotNull);

    // Médico: invita administradores (no cuidadores) y solo escribe el correo.
    store.login('medico@correo.com', 'cuidado123');
    expect(store.createInvitation('cuidador2@correo.com', UserRole.caregiver).error, isNotNull);
    expect(store.createInvitation('no-es-correo', UserRole.caregiverAdmin).error, isNotNull);
    expect(store.createInvitation('ana@correo.com', UserRole.caregiverAdmin).error, contains('Ya existe'));
    final invAdmin = store.createInvitation('Rosa.Diaz@Gmail.com', UserRole.caregiverAdmin);
    expect(invAdmin.error, isNull);
    expect(invAdmin.code, hasLength(8));
    expect(invAdmin.invitation!.email, 'rosa.diaz@gmail.com');
    expect(jsonEncode(store.data.toJson()), isNot(contains(invAdmin.code!))); // el código no se guarda
    expect(store.canManageAccount(luis), isFalse);
    expect(store.promoteToCaregiverAdmin(luis.id), isNull);
    store.logout();

    // La persona invitada crea su cuenta con su propia contraseña.
    String? accept(String code, String password, [String? confirm]) => store.acceptInvitation(
      email: ' ROSA.DIAZ@gmail.com',
      code: code,
      name: 'Rosa Díaz',
      password: password,
      confirm: confirm ?? password,
    );
    expect(accept('AAAA-AAAA', 'Nube#2026!'), contains('incorrectos'));
    expect(accept(invAdmin.code!, 'Co#1'), contains('8 caracteres'));
    expect(accept(invAdmin.code!, 'solamenteletras1!'), contains('mayúscula'));
    expect(accept(invAdmin.code!, 'Rosa#2026'), contains('nombre'));
    expect(accept(invAdmin.code!, 'Nube#2026!', 'Nube#2027!'), contains('no coinciden'));
    expect(accept(formatInviteCode(invAdmin.code!).toLowerCase(), 'Nube#2026!'), isNull);
    expect(store.isCaregiverAdmin, isTrue);
    expect(store.currentCaregiver!.email, 'rosa.diaz@gmail.com');
    store.logout();
    expect(store.checkInvitation('rosa.diaz@gmail.com', invAdmin.code!).error, isNotNull); // un solo uso
    expect(store.login('rosa.diaz@gmail.com', 'Nube#2026!').result, LoginResult.ok);

    // Administrador: invita cuidadores, no administradores ni médicos.
    expect(store.createInvitation('medico2@correo.com', UserRole.doctor).error, isNotNull);
    expect(store.createInvitation('admin3@correo.com', UserRole.caregiverAdmin).error, isNotNull);
    final invCare = store.createInvitation('pedro@gmail.com', UserRole.caregiver, shiftStart: 600, shiftEnd: 900);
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
    expect(store.upsertCaregiver(sofia.copy()..role = UserRole.caregiverAdmin), isNotNull); // no puede ascender
    expect(store.upsertCaregiver(doctor.copy()..name = 'Otro nombre'), isNotNull);
    expect(
      store.upsertCaregiver(Caregiver(id: newId(), name: 'Nueva', email: 'n@correo.com', passwordHash: 'x')),
      contains('invitación'),
    );
    expect(store.deactivateCaregiver(luis.id), isNotNull); // ya es administrador: lo gestiona el médico
    store.logout();

    // El código anterior al reenvío no sirve y 5 intentos fallidos bloquean la invitación.
    expect(store.checkInvitation('pedro@gmail.com', invCare.code!).error, isNotNull);
    for (var i = 0; i < 4; i++) {
      store.checkInvitation('pedro@gmail.com', 'ZZZZZZZZ');
    }
    expect(store.checkInvitation('pedro@gmail.com', resent.code!).error, contains('Demasiados intentos'));

    // Reenviarla la desbloquea; la cuenta toma el turno que puso el administrador.
    store.login('rosa.diaz@gmail.com', 'Nube#2026!');
    final third = store.resendInvitation(invCare.invitation!.id);
    store.logout();
    expect(
      store.acceptInvitation(
        email: 'pedro@gmail.com',
        code: third.code!,
        name: 'Pedro Gómez',
        password: 'Tigre#2026',
        confirm: 'Tigre#2026',
      ),
      isNull,
    );
    expect(store.currentCaregiver!.role, UserRole.caregiver);
    expect(store.currentCaregiver!.shiftStart, 600);
    expect(store.createInvitation('otra@gmail.com', UserRole.caregiver).error, isNotNull); // un cuidador no invita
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

  test('regla de contraseña: 8+ caracteres, mayúscula, número, carácter especial y sin nombre', () {
    expect(validatePassword('Zorro#2026', name: 'Marta Ruiz', email: 'marta@gmail.com'), isNull);
    expect(validatePassword('Ab#1'), contains('8 caracteres'));
    expect(validatePassword('zorro#2026'), contains('mayúscula'));
    expect(validatePassword('Zorro#abcd'), contains('número'));
    expect(validatePassword('Zorro2026x'), contains('carácter especial'));
    expect(validatePassword('Zorro 2026'), contains('carácter especial')); // el espacio no cuenta
    // Ni el nombre, ni el apellido (con o sin acentos y mayúsculas), ni el usuario del correo.
    expect(validatePassword('Marta#2026', name: 'Marta Ruiz'), contains('nombre'));
    expect(validatePassword('Mi#RUIZ2026', name: 'Marta Ruiz'), contains('nombre'));
    expect(validatePassword('Gomez#2026', name: 'Pedro Gómez'), contains('nombre'));
    expect(validatePassword('Sol#mrodriguez9', email: 'mrodriguez@gmail.com'), contains('correo'));
    // Palabras muy cortas (de, la) no se consideran.
    expect(validatePassword('Zorro#2026', name: 'Ana de la Cruz'), isNull);
  });

  test('cada quien cambia su propia contraseña con la regla nueva', () async {
    final store = await _freshStore();
    store.login('luis@correo.com', 'cuidado123');
    expect(store.changePassword('equivocada1', 'Sol#Nuevo26', 'Sol#Nuevo26'), contains('actual'));
    expect(store.changePassword('cuidado123', 'abc', 'abc'), contains('8 caracteres'));
    expect(store.changePassword('cuidado123', 'sol#nuevo26', 'sol#nuevo26'), contains('mayúscula'));
    expect(store.changePassword('cuidado123', 'Luis#Nuevo26', 'Luis#Nuevo26'), contains('nombre')); // Luis Morales
    expect(store.changePassword('cuidado123', 'Sol#Nuevo26', 'Sol#Nuevo27'), contains('no coinciden'));
    expect(store.changePassword('cuidado123', 'Sol#Nuevo26', 'Sol#Nuevo26'), isNull);
    store.logout();
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.invalid);
    expect(store.login('luis@correo.com', 'Sol#Nuevo26').result, LoginResult.ok);
    expect(store.changePassword('Sol#Nuevo26', 'Sol#Nuevo26', 'Sol#Nuevo26'), contains('distinta'));
  });

  test('más de 3 intentos fallidos bloquean la cuenta y generan un aviso para su dueño', () async {
    final store = await _freshStore();
    for (var i = 1; i <= 2; i++) {
      final o = store.login('luis@correo.com', 'mal$i');
      expect(o.result, LoginResult.invalid, reason: 'intento $i');
      expect(o.attemptsLeft, isNull);
    }
    expect(store.data.securityAlerts, isEmpty);
    // Al tercer fallo se avisa, pero aún se puede intentar una vez más.
    final third = store.login('luis@correo.com', 'mal3');
    expect(third.result, LoginResult.invalid);
    expect(third.attemptsLeft, 1);
    expect(store.data.securityAlerts, hasLength(1));
    final fourth = store.login('luis@correo.com', 'mal4');
    expect(fourth.result, LoginResult.locked);
    expect(fourth.until!.isAfter(DateTime.now().add(const Duration(minutes: 14))), isTrue);
    expect(store.data.securityAlerts, hasLength(1));
    expect(store.data.securityAlerts.first.email, 'luis@correo.com');

    // Bloqueada: ni con la contraseña correcta entra.
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.locked);

    // Pasado el bloqueo, el dueño entra y ve el aviso solo en su cuenta.
    store.data.attempts['luis@correo.com']!.lockedUntil = DateTime.now().subtract(const Duration(seconds: 1));
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.pendingSecurityAlerts, hasLength(1));
    store.logout();
    store.login('ana@correo.com', 'cuidado123');
    expect(store.pendingSecurityAlerts, isEmpty);
    store.logout();

    // "Fui yo": se ignora.
    store.login('luis@correo.com', 'cuidado123');
    store.dismissSecurityAlerts();
    expect(store.pendingSecurityAlerts, isEmpty);

    // Acertar en el último intento (tras el aviso) deja entrar y muestra el aviso.
    store.logout();
    store.data.attempts.clear();
    store.data.securityAlerts.clear();
    for (var i = 0; i < 3; i++) {
      store.login('luis@correo.com', 'mal$i');
    }
    expect(store.login('luis@correo.com', 'cuidado123').result, LoginResult.ok);
    expect(store.pendingSecurityAlerts, hasLength(1));
    store.logout();

    // Un correo que no existe no genera aviso para nadie.
    store.data.securityAlerts.clear();
    store.logout();
    for (var i = 0; i < 4; i++) {
      store.login('nadie@correo.com', 'mal$i');
    }
    expect(store.data.securityAlerts, isEmpty);
  });

  test('"No fui yo": cambiar la contraseña atiende el aviso', () async {
    final store = await _freshStore();
    for (var i = 0; i < 4; i++) {
      store.login('luis@correo.com', 'mal$i');
    }
    store.data.attempts['luis@correo.com']!.lockedUntil = DateTime.now().subtract(const Duration(seconds: 1));
    store.login('luis@correo.com', 'cuidado123');
    expect(store.pendingSecurityAlerts, hasLength(1));
    expect(store.changePassword('cuidado123', 'Sol#Nuevo26', 'Sol#Nuevo26'), isNull);
    expect(store.pendingSecurityAlerts, isEmpty);
  });

  testWidgets('al volver a entrar, el dueño ve «¿Fuiste tú?» y puede ir a cambiar su contraseña', (tester) async {
    late AppStore store;
    await tester.runAsync(() async => store = await _freshStore());
    for (var i = 0; i < 4; i++) {
      store.login('luis@correo.com', 'mal$i');
    }
    store.data.attempts['luis@correo.com']!.lockedUntil = DateTime.now().subtract(const Duration(seconds: 1));
    await _login(tester, store, account: 'Usar cuenta de cuidador');
    expect(find.text('Intentos de acceso a tu cuenta'), findsOneWidget);
    expect(find.textContaining('¿Fuiste tú?'), findsOneWidget);
    await tester.tap(find.text('No fui yo'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar contraseña'), findsOneWidget);
    expect(find.textContaining('Como no fuiste tú'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
}

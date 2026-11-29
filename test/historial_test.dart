import 'dart:io';

import 'package:cuidado_familiar/models.dart';
import 'package:cuidado_familiar/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePaths extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
  _FakePaths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

Future<AppStore> _freshStore() async {
  PathProviderPlatform.instance = _FakePaths(Directory.systemTemp.createTempSync('cf_hist').path);
  return AppStore.load();
}

/// Resumen del historial de los días ya terminados (no depende de la hora en que corra la prueba).
(int, int, String) _pasado(AppStore store) {
  final now = DateTime.now();
  final r = store.history(DateTime(now.year, now.month, now.day - 30), DateTime(now.year, now.month, now.day - 1));
  // Un solo texto: Dart compara las listas por identidad, no por contenido.
  final detalle = [for (final e in r.entries) '${e.date.toIso8601String()} ${e.medName} ${e.status.name}'];
  return (r.done, r.total, detalle.join('\n'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting('es_MX'));

  group('cambiar la receta no altera el historial pasado', () {
    late AppStore store;
    late Medication losartan;

    setUp(() async {
      store = await _freshStore();
      store.login('medico@correo.com', 'cuidado123');
      losartan = store.data.medications.firstWhere((m) => m.name == 'Losartán');
    });

    test('al cambiar una hora desde el medicamento', () {
      final antes = _pasado(store);
      final cambio = losartan.copy()..schedules.first.minutes = 480; // 07:00 -> 08:00
      expect(store.upsertMedication(cambio), isNull);
      expect(_pasado(store), antes);
    });

    test('al cambiar los días desde la receta vigente', () {
      final antes = _pasado(store);
      final cambio = losartan.copy()..schedules.first.weekdays = {1};
      expect(
        store.updatePrescription(store.data.prescriptions.first.id, diagnosis: 'Control', edited: [cambio]),
        isNull,
      );
      expect(_pasado(store), antes);
    });

    test('al quitar un horario', () {
      final antes = _pasado(store);
      final cambio = losartan.copy()..schedules.removeAt(0);
      expect(store.upsertMedication(cambio), isNull);
      expect(_pasado(store), antes);
    });
  });

  group('el día del cambio', () {
    final now = DateTime(2026, 3, 10, 10); // martes, 10:00
    final today = DateTime(2026, 3, 10);
    final yesterday = DateTime(2026, 3, 9);
    final tomorrow = DateTime(2026, 3, 11);
    late AppStore store;

    Medication med(int minutes) => Medication(
      id: 'm',
      name: 'Prueba',
      strength: '',
      unitsPerDose: 1,
      stock: 20,
      threshold: 5,
      capacity: 30,
      createdAt: DateTime(2026, 3, 1),
      schedules: [DoseSchedule(id: 's', minutes: minutes, weekdays: {1, 2, 3, 4, 5, 6, 7})],
    );

    /// Cambia la hora (o quita el horario con null) a las 10:00.
    void cambiar(Medication m, int? minutes, {DateTime? at, bool registrada = false}) => m.changeSchedules(
      [if (minutes != null) DoseSchedule(id: 's', minutes: minutes, weekdays: {1, 2, 3, 4, 5, 6, 7})],
      at ?? now,
      isRecorded: (_) => registrada,
    );

    List<String> horas(DateTime day) => [for (final s in store.slotsOn(day)) fmtHm(s.date)];

    void usar(Medication m) => store.data.medications = [m];

    setUp(() async => store = await _freshStore());

    test('si ambas horas están por venir, se aplica hoy', () {
      final m = med(13 * 60);
      cambiar(m, 15 * 60);
      usar(m);
      expect(horas(yesterday), ['13:00']);
      expect(horas(today), ['15:00']);
      expect(horas(tomorrow), ['15:00']);
    });

    test('si la dosis de hoy ya pasó, la hora nueva empieza mañana', () {
      final m = med(7 * 60);
      cambiar(m, 21 * 60);
      usar(m);
      expect(horas(today), ['07:00']);
      expect(horas(tomorrow), ['21:00']);
    });

    test('si la dosis de hoy ya se registró, no se vuelve a pedir', () {
      final m = med(13 * 60);
      cambiar(m, 14 * 60, registrada: true);
      usar(m);
      expect(horas(today), ['13:00']);
      expect(horas(tomorrow), ['14:00']);
    });

    test('si la hora nueva ya pasó, la dosis de hoy no se pierde', () {
      final m = med(13 * 60);
      cambiar(m, 9 * 60);
      usar(m);
      expect(horas(today), ['13:00']);
      expect(horas(tomorrow), ['09:00']);
    });

    test('dos cambios seguidos no duplican la dosis de hoy', () {
      final m = med(13 * 60);
      cambiar(m, 9 * 60);
      cambiar(m, 15 * 60, at: now.add(const Duration(minutes: 1)));
      usar(m);
      expect(horas(today), ['13:00']);
      expect(horas(tomorrow), ['15:00']);
    });

    test('un horario quitado deja de pedirse y conserva su pasado', () {
      final m = med(13 * 60);
      cambiar(m, null);
      usar(m);
      expect(horas(yesterday), ['13:00']);
      expect(horas(today), isEmpty);
      expect(horas(tomorrow), isEmpty);
    });

    test('las versiones anteriores se guardan en el archivo', () {
      final m = med(7 * 60);
      cambiar(m, 21 * 60);
      usar(Medication.fromJson(m.toJson()));
      expect(horas(yesterday), ['07:00']);
      expect(horas(tomorrow), ['21:00']);
    });

    test('un registro sin horario conocido sigue en el historial', () {
      usar(med(13 * 60));
      store.data.logs = [
        DoseLog(
          id: 'l',
          medicationId: 'm',
          medicationName: 'Prueba',
          scheduledAt: DateTime(2026, 3, 9, 8),
          recordedAt: DateTime(2026, 3, 9, 8, 2),
          caregiverName: 'Ana',
          status: DoseLogStatus.administered,
        ),
      ];
      final r = store.history(yesterday, yesterday);
      expect(r.done, 1);
      expect(r.total, 2); // la registrada a las 08:00 y la de las 13:00 sin registro
    });
  });
}

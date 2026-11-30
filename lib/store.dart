import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import 'services.dart';
import 'theme.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

enum LoginResult { ok, invalid, locked }

class LoginOutcome {
  LoginOutcome(this.result, [this.until]);
  final LoginResult result;
  final DateTime? until;
}

/// Escalas de texto disponibles en Ajustes (índice 0 a 6).
const textScales = <double>[0.85, 0.95, 1.0, 1.1, 1.25, 1.4, 1.6];

/// Resultado de una operación con invitaciones: la invitación, el código en claro (si se generó) o un error.
class InviteResult {
  InviteResult(this.invitation, this.code) : error = null;
  InviteResult.error(this.error) : invitation = null, code = null;
  final Invitation? invitation;
  final String? code;
  final String? error;
}

class SignupLinkResult {
  SignupLinkResult(this.link) : error = null;
  SignupLinkResult.error(this.error) : link = null;
  final SignupLink? link;
  final String? error;
}

class AppStore extends ChangeNotifier {
  AppStore._(this.data, this._dir);

  AppData data;
  final Directory _dir;
  Future<void> _saving = Future.value();
  Timer? _notifyTimer;

  String get voiceDir => '${_dir.path}/voz';
  File get _file => File('${_dir.path}/datos.json');

  static Future<AppStore> load() async {
    final dir = await getApplicationDocumentsDirectory();
    await Directory('${dir.path}/voz').create(recursive: true);
    AppData? loaded;
    final file = File('${dir.path}/datos.json');
    if (await file.exists()) {
      try {
        loaded = AppData.fromJson(jsonDecode(await file.readAsString()));
      } catch (e) {
        debugPrint('Datos ilegibles, se cargan los de ejemplo: $e');
      }
    }
    final store = AppStore._(loaded ?? _seed(), dir);
    AppTheme.highContrast = store.data.settings.highContrast;
    final migrated = store._ensureDoctor();
    if (store._syncRefills() || migrated) store.commit();
    return store;
  }

  /// Los datos de versiones anteriores no tenían médico: se agrega la cuenta de demostración
  /// para que alguien pueda recetar y administrar el expediente.
  bool _ensureDoctor() {
    if (data.caregivers.any((c) => c.isDoctor && c.active)) return false;
    final doctor = _demoDoctor();
    if (emailExists(doctor.email)) return false;
    data.caregivers.insert(0, doctor);
    return true;
  }

  static Caregiver _demoDoctor() => Caregiver(
    id: newId(),
    name: 'Dra. Laura Méndez',
    email: 'medico@correo.com',
    passwordHash: hashPassword('cuidado123', 'medico@correo.com'),
    role: UserRole.doctor,
    license: '12345678',
    specialty: 'Geriatría',
  );

  /// Guarda en disco y avisa a la interfaz.
  void commit() {
    AppTheme.highContrast = data.settings.highContrast;
    final json = jsonEncode(data.toJson());
    _saving = _saving.then((_) => _file.writeAsString(json, flush: true)).catchError((Object e) {
      debugPrint('No se pudo guardar: $e');
      return _file;
    });
    notifyListeners();
  }

  /// Aplica un cambio simple sobre los datos y lo guarda.
  void mutate(void Function(AppData d) change) {
    change(data);
    commit();
  }

  // ---------- Sesión ----------

  static String hashPassword(String password, String email) =>
      sha256.convert(utf8.encode('${email.toLowerCase()}|$password')).toString();

  Caregiver? get currentCaregiver {
    final id = data.sessionCaregiverId;
    if (id == null) return null;
    for (final c in data.caregivers) {
      if (c.id == id && c.active) return c;
    }
    return null;
  }

  bool get isDoctor => currentCaregiver?.isDoctor ?? false;
  bool get isCaregiverAdmin => currentCaregiver?.isCaregiverAdmin ?? false;

  /// Lado de la familia: cuidadores y cuidadores administradores.
  bool get isCaregiver => currentCaregiver != null && !isDoctor;

  /// Cuidadores activos de ambos niveles (sin el médico): tienen turnos y registran dosis.
  List<Caregiver> get activeCaregivers => data.caregivers.where((c) => c.active && !c.isDoctor).toList();
  List<Caregiver> get activeDoctors => data.caregivers.where((c) => c.active && c.isDoctor).toList();
  List<Caregiver> get activeCaregiverAdmins => data.caregivers.where((c) => c.active && c.isCaregiverAdmin).toList();
  List<Caregiver> get activeRegularCaregivers =>
      data.caregivers.where((c) => c.active && c.role == UserRole.caregiver).toList();

  /// Quién administra a quién: el médico a médicos y cuidadores administradores;
  /// el cuidador administrador a los cuidadores.
  bool canManageAccount(Caregiver target) {
    if (isDoctor) return target.isDoctor || target.isCaregiverAdmin;
    if (isCaregiverAdmin) return target.role == UserRole.caregiver;
    return false;
  }

  /// Roles que la persona en sesión puede asignar. El médico puede pasar a un administrador a
  /// cuidador, pero no crear cuidadores directamente.
  List<UserRole> assignableRoles({required bool isNew}) {
    if (isDoctor) {
      return isNew
          ? const [UserRole.caregiverAdmin, UserRole.doctor]
          : const [UserRole.caregiver, UserRole.caregiverAdmin, UserRole.doctor];
    }
    if (isCaregiverAdmin) return const [UserRole.caregiver];
    return const [];
  }

  Caregiver? get caregiverOnShift {
    for (final c in activeCaregivers) {
      if (c.isOnShift()) return c;
    }
    return null;
  }

  double get textScale => textScales[data.settings.textSizeIndex.clamp(0, textScales.length - 1)];

  LoginOutcome login(String email, String password) {
    final key = email.trim().toLowerCase();
    var attempt = data.attempts[key] ?? LoginAttempt();
    final lockedUntil = attempt.lockedUntil;
    if (lockedUntil != null && lockedUntil.isAfter(DateTime.now())) {
      return LoginOutcome(LoginResult.locked, lockedUntil);
    }
    if (lockedUntil != null) attempt = LoginAttempt();

    final match = data.caregivers.where((c) => c.email.toLowerCase() == key && c.active);
    if (match.isNotEmpty && _sameHash(match.first.passwordHash, hashPassword(password, key))) {
      data.attempts.remove(key);
      data.sessionCaregiverId = match.first.id;
      commit();
      if (data.settings.pushEnabled) Notifications.requestPermission();
      return LoginOutcome(LoginResult.ok);
    }

    attempt.failed += 1;
    if (attempt.failed >= 5) {
      final until = DateTime.now().add(const Duration(minutes: 15));
      data.attempts[key] = LoginAttempt(failed: 0, lockedUntil: until);
      commit();
      return LoginOutcome(LoginResult.locked, until);
    }
    data.attempts[key] = attempt;
    commit();
    return LoginOutcome(LoginResult.invalid);
  }

  /// Cada persona cambia su propia contraseña; hace falta la actual.
  String? changePassword(String current, String next, String confirm) {
    final me = currentCaregiver;
    if (me == null) return 'Inicia sesión primero.';
    if (!_sameHash(me.passwordHash, hashPassword(current, me.email))) return 'La contraseña actual no es correcta.';
    final weak = validatePassword(next);
    if (weak != null) return weak;
    if (next != confirm) return 'Las contraseñas no coinciden.';
    if (next == current) return 'La nueva contraseña debe ser distinta de la actual.';
    me.passwordHash = hashPassword(next, me.email);
    commit();
    return null;
  }

  void logout() {
    data.sessionCaregiverId = null;
    commit();
  }

  // ---------- Dosis ----------

  List<DoseSlot> slotsOn(DateTime day) => _slots(data.medications, day);

  static List<DoseSlot> _slots(List<Medication> meds, DateTime day) {
    final result = <DoseSlot>[];
    for (final med in meds) {
      for (final s in med.schedules) {
        if (!s.weekdays.contains(day.weekday)) continue;
        final date = DateTime(day.year, day.month, day.day, s.minutes ~/ 60, s.minutes % 60);
        if (date.isBefore(med.createdAt) || !med.isActiveOn(date)) continue;
        result.add(DoseSlot(med, s, date));
      }
    }
    result.sort((a, b) => a.date.compareTo(b.date));
    return result;
  }

  DoseLog? logFor(DoseSlot slot) {
    for (final l in data.logs) {
      if (l.medicationId == slot.med.id && l.scheduledAt.difference(slot.date).inSeconds.abs() < 60) {
        return l;
      }
    }
    return null;
  }

  DoseStatus statusOf(DoseSlot slot) {
    final l = logFor(slot);
    if (l != null) {
      return l.status == DoseLogStatus.administered ? DoseStatus.administered : DoseStatus.omitted;
    }
    return DateTime.now().isAfter(slot.date.add(const Duration(hours: 1))) ? DoseStatus.late : DoseStatus.pending;
  }

  /// Una administración del mismo medicamento en las últimas 3 horas se considera posible duplicado.
  DoseLog? duplicateWarning(DoseSlot slot) {
    final now = DateTime.now();
    DoseLog? latest;
    for (final l in data.logs) {
      if (l.medicationId != slot.med.id || l.status != DoseLogStatus.administered) continue;
      if (l.recordedAt.isAfter(now) || now.difference(l.recordedAt) >= const Duration(hours: 3)) continue;
      if (latest == null || l.recordedAt.isAfter(latest.recordedAt)) latest = l;
    }
    return latest;
  }

  DoseLog register(
    DoseSlot slot, {
    required bool duplicate,
    String? noteId,
    DoseLogStatus status = DoseLogStatus.administered,
  }) {
    final cg = currentCaregiver;
    final entry = DoseLog(
      id: newId(),
      medicationId: slot.med.id,
      medicationName: slot.med.fullName,
      scheduledAt: slot.date,
      recordedAt: DateTime.now(),
      caregiverId: cg?.id,
      caregiverName: cg?.name ?? '-',
      status: status,
      possibleDuplicate: duplicate,
      voiceNoteId: noteId,
    );
    data.logs.add(entry);
    if (status == DoseLogStatus.administered) {
      for (final m in data.medications) {
        if (m.id == slot.med.id) {
          m.stock = (m.stock - slot.med.unitsPerDose).clamp(0, 1 << 30);
        }
      }
      _syncRefills();
    }
    commit();
    return entry;
  }

  /// Medicamentos con tratamiento vigente (los suspendidos se conservan para el historial).
  List<Medication> get activeMedications => data.medications.where((m) => m.isActive).toList();

  List<Medication> get lowStockMedications => activeMedications.where((m) => m.isLow).toList();

  // ---------- Historial ----------

  HistoryResult history(DateTime from, DateTime to) {
    final now = DateTime.now();
    var day = DateTime(from.year, from.month, from.day);
    final end = to.isAfter(now) ? now : to;
    final last = DateTime(end.year, end.month, end.day);
    final entries = <HistoryEntry>[];
    final days = <DayCompliance>[];
    var done = 0, total = 0;
    while (!day.isAfter(last)) {
      var dayDone = 0, dayTotal = 0;
      for (final slot in slotsOn(day)) {
        if (slot.date.isAfter(now)) continue;
        dayTotal++;
        final l = logFor(slot);
        if (l != null) {
          if (l.status == DoseLogStatus.administered) dayDone++;
          entries.add(HistoryEntry(slot.id, slot.date, slot.med.name, l.status, l.possibleDuplicate, l.caregiverName));
        } else {
          entries.add(HistoryEntry(slot.id, slot.date, slot.med.name, DoseLogStatus.omitted, false, null));
        }
      }
      if (dayTotal > 0) days.add(DayCompliance(day, dayDone / dayTotal));
      done += dayDone;
      total += dayTotal;
      day = DateTime(day.year, day.month, day.day + 1);
    }
    entries.sort((a, b) => b.date.compareTo(a.date));
    return HistoryResult(entries, days, done, total);
  }

  // ---------- Permisos ----------

  String? _requireDoctor() => isDoctor ? null : 'Solo el médico puede hacer esto.';
  String? _requireCaregiver() => isCaregiver ? null : 'Solo los cuidadores pueden hacer esto.';
  String? _requireCaregiverAdmin() => isCaregiverAdmin ? null : 'Solo el cuidador administrador puede hacer esto.';

  // ---------- Medicamentos ----------

  Medication? medicationById(String id) {
    for (final m in data.medications) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// El médico ajusta dosis, indicaciones, horarios o duración de un medicamento.
  String? upsertMedication(Medication med) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    final i = data.medications.indexWhere((m) => m.id == med.id);
    if (i >= 0) {
      data.medications[i] = med.copy();
    } else {
      data.medications.add(med.copy()..prescribedBy = currentCaregiver!.name);
    }
    _syncRefills();
    commit();
    rescheduleNotifications();
    return null;
  }

  /// Suspende el tratamiento desde este momento. No se borra, para conservar el historial de dosis.
  String? suspendMedication(String id) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    _suspend(id, DateTime.now());
    _syncRefills();
    commit();
    rescheduleNotifications();
    return null;
  }

  void _suspend(String id, DateTime at) {
    final med = medicationById(id);
    if (med == null) return;
    med.endsAt = at;
    data.refills.removeWhere((r) => r.medicationId == id && r.status == RefillStatus.pending);
  }

  /// Los cuidadores llevan el inventario: existencia, umbral, capacidad y precio.
  String? updateInventory(
    String id, {
    required int stock,
    required int threshold,
    required int capacity,
    required double unitPrice,
  }) {
    final denied = _requireCaregiver();
    if (denied != null) return denied;
    final med = medicationById(id);
    if (med == null) return 'El medicamento ya no existe.';
    med
      ..stock = stock
      ..threshold = threshold
      ..capacity = capacity
      ..unitPrice = unitPrice;
    _syncRefills();
    commit();
    return null;
  }

  void restock(String id, int amount) {
    for (final m in data.medications) {
      if (m.id == id) {
        m.stock += amount;
        if (m.capacity < m.stock) m.capacity = m.stock;
      }
    }
    _syncRefills();
    commit();
  }

  // ---------- Reposición automática con autorización y pago por PayPal ----------

  List<RefillRequest> get openRefills => data.refills.where((r) => r.isOpen).toList();

  List<RefillRequest> get closedRefills =>
      data.refills.where((r) => !r.isOpen).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  int get pendingRefillCount => data.refills.where((r) => r.status == RefillStatus.pending).length;

  RefillRequest? refillById(String id) {
    for (final r in data.refills) {
      if (r.id == id) return r;
    }
    return null;
  }

  RefillRequest? openRefillFor(String medId) {
    for (final r in data.refills) {
      if (r.medicationId == medId && r.isOpen) return r;
    }
    return null;
  }

  bool _recentlyRejected(String medId) => data.refills.any(
    (r) =>
        r.medicationId == medId &&
        r.status == RefillStatus.rejected &&
        DateTime.now().difference(r.updatedAt) < const Duration(hours: 24),
  );

  RefillRequest _newRefill(Medication med) {
    final missing = med.capacity - med.stock;
    final qty = missing < 1 ? 1 : missing; // por defecto se pide lo que falta para llenar
    return RefillRequest(
      id: newId(),
      medicationId: med.id,
      medicationName: med.fullName,
      quantity: qty,
      amount: qty * med.unitPrice,
      currency: data.pharmacy.currency,
      createdAt: DateTime.now(),
    );
  }

  /// Crea sola la solicitud cuando un medicamento llega al umbral, y la retira si ya no hace falta.
  /// Devuelve true si cambió algo (quien llama se encarga de guardar).
  bool _syncRefills() {
    var changed = false;
    for (final med in data.medications) {
      final open = openRefillFor(med.id);
      final needed = med.isLow && med.isActive;
      if (needed && open == null && !_recentlyRejected(med.id)) {
        data.refills.insert(0, _newRefill(med));
        Notifications.showNow(
          'Reposición pendiente: ${med.name}',
          'Quedan ${med.stock} tabletas. El cuidador administrador debe autorizarla y pagarla con PayPal.',
        );
        changed = true;
      } else if (!needed && open != null && open.status == RefillStatus.pending) {
        data.refills.remove(open);
        changed = true;
      }
    }
    return changed;
  }

  /// Solicitud manual (cuando aún no se llegó al umbral).
  void requestRefill(Medication med) {
    if (openRefillFor(med.id) != null) return;
    data.refills.insert(0, _newRefill(med));
    commit();
  }

  /// El cuidador administrador autoriza la reposición (la familia paga); queda pendiente el pago por PayPal.
  String? authorizeRefill(String id, {required int quantity, required double amount}) {
    final denied = _requireCaregiverAdmin();
    if (denied != null) return denied;
    if (!data.pharmacy.hasPayPal) return 'Configura primero el usuario de PayPal de la farmacia.';
    if (quantity < 1 || amount <= 0) return 'Indica una cantidad y un monto válidos.';
    final r = refillById(id);
    if (r == null || r.status != RefillStatus.pending) return 'Esta solicitud ya no está pendiente.';
    final now = DateTime.now();
    r
      ..quantity = quantity
      ..amount = amount
      ..currency = data.pharmacy.currency
      ..status = RefillStatus.awaitingPayment
      ..authorizedBy = currentCaregiver?.name
      ..authorizedAt = now
      ..updatedAt = now;
    commit();
    return null;
  }

  String? rejectRefill(String id) {
    final denied = _requireCaregiverAdmin();
    if (denied != null) return denied;
    final r = refillById(id);
    if (r == null || (r.status != RefillStatus.pending && r.status != RefillStatus.awaitingPayment)) {
      return 'Esta solicitud ya no se puede rechazar.';
    }
    r
      ..status = RefillStatus.rejected
      ..updatedAt = DateTime.now();
    commit();
    return null;
  }

  /// La app no puede verificar el pago de PayPal: el cuidador administrador confirma que lo realizó.
  String? markRefillPaid(String id) {
    final denied = _requireCaregiverAdmin();
    if (denied != null) return denied;
    final r = refillById(id);
    if (r == null || r.status != RefillStatus.awaitingPayment) return 'Esta solicitud no espera pago.';
    final now = DateTime.now();
    r
      ..status = RefillStatus.paid
      ..paidAt = now
      ..updatedAt = now;
    commit();
    return null;
  }

  void markRefillOrdered(String id) {
    final r = refillById(id);
    if (r == null || r.status != RefillStatus.paid) return;
    final now = DateTime.now();
    r
      ..status = RefillStatus.ordered
      ..orderedAt = now
      ..updatedAt = now;
    commit();
  }

  void markRefillReceived(String id, int received) {
    final r = refillById(id);
    if (r == null || (r.status != RefillStatus.ordered && r.status != RefillStatus.paid)) return;
    r
      ..status = RefillStatus.received
      ..updatedAt = DateTime.now();
    restock(r.medicationId, received); // suma al inventario y guarda
  }

  /// Enlace de pago de PayPal.me de la farmacia con el monto autorizado.
  Uri? paypalUri(RefillRequest r) {
    final handle = data.pharmacy.paypalHandle;
    if (handle.isEmpty || r.amount <= 0) return null;
    return Uri.https('www.paypal.com', '/paypalme/$handle/${r.amount.toStringAsFixed(2)}${r.currency}');
  }

  /// Correo de pedido a la farmacia, con los datos del pago realizado.
  Uri orderUri(RefillRequest r) {
    final subject = 'Pedido de reposición: ${r.medicationName}';
    final body =
        'Hola, solicitamos ${r.quantity} tabletas de ${r.medicationName} '
        'para ${data.patient.fullName}.\n\n'
        'Pago por PayPal: ${fmtMoney(r.amount, r.currency)}'
        '${r.paidAt == null ? '' : ' (${fmtDateTime(r.paidAt!)})'}\n'
        'Autorizado por: ${r.authorizedBy ?? '-'}\n'
        'Referencia: ${r.id.substring(0, 8)}';
    return Uri.parse(
      'mailto:${data.pharmacy.email}'
      '?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
    );
  }

  /// Reprograma los recordatorios (con una pausa para no repetirlo en cada tecla).
  void rescheduleNotifications() {
    _notifyTimer?.cancel();
    _notifyTimer = Timer(const Duration(milliseconds: 600), () => Notifications.reschedule(data));
  }

  // ---------- Notas de voz ----------

  VoiceNote addNote(String fileName, Duration duration) {
    final note = VoiceNote(
      id: newId(),
      fileName: fileName,
      date: DateTime.now(),
      durationMs: duration.inMilliseconds,
      caregiverName: currentCaregiver?.name ?? '-',
    );
    data.notes.insert(0, note);
    commit();
    return note;
  }

  void setNoteText(String id, String text) {
    for (final n in data.notes) {
      if (n.id == id) n.text = text;
    }
    commit();
  }

  void deleteNote(String id) {
    for (final n in data.notes.where((n) => n.id == id)) {
      try {
        File('$voiceDir/${n.fileName}').deleteSync();
      } catch (_) {}
    }
    data.notes.removeWhere((n) => n.id == id);
    commit();
  }

  // ---------- Recetas y expediente (solo el médico) ----------

  Prescription? prescriptionById(String id) {
    for (final p in data.prescriptions) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Emite una receta: da de alta los medicamentos nuevos, suspende los indicados y guarda una copia
  /// del tratamiento completo tal como quedó.
  String? addPrescription({
    required String diagnosis,
    String instructions = '',
    List<Medication> newMedications = const [],
    Set<String> suspendIds = const {},
  }) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    if (diagnosis.trim().isEmpty) return 'Escribe el diagnóstico.';
    if (newMedications.any((m) => m.name.trim().isEmpty)) return 'Todos los medicamentos necesitan nombre.';
    final continuing = activeMedications.where((m) => !suspendIds.contains(m.id)).toList();
    if (newMedications.isEmpty && continuing.isEmpty) return 'La receta debe incluir al menos un medicamento.';

    final doctor = currentCaregiver!;
    final now = DateTime.now();
    final suspendedNames = <String>[];
    for (final id in suspendIds) {
      final med = medicationById(id);
      if (med == null || !med.isActive) continue;
      suspendedNames.add(med.fullName);
      _suspend(id, now);
    }
    final added = <Medication>[];
    for (final draft in newMedications) {
      final days = draft.treatmentDays;
      final med = draft.copy()
        ..name = draft.name.trim()
        ..strength = draft.strength.trim()
        ..createdAt =
            now // las tomas empiezan a contar desde que se emite la receta
        ..prescribedBy = doctor.name;
      med.setTreatmentDays(days);
      data.medications.add(med);
      added.add(med);
    }

    data.prescriptions.insert(
      0,
      Prescription(
        id: newId(),
        createdAt: now,
        doctorName: doctor.name,
        doctorLicense: doctor.license,
        doctorSpecialty: doctor.specialty,
        diagnosis: diagnosis.trim(),
        instructions: instructions.trim(),
        suspended: suspendedNames,
        items: [
          for (final m in added) PrescriptionItem.fromMedication(m, isNew: true),
          for (final m in continuing) PrescriptionItem.fromMedication(m, isNew: false),
        ],
      ),
    );
    _syncRefills();
    commit();
    rescheduleNotifications();
    return null;
  }

  /// Solo la receta vigente (la más reciente) se puede modificar; las anteriores quedan como historial.
  bool canEditPrescription(Prescription p) =>
      isDoctor && data.prescriptions.isNotEmpty && data.prescriptions.first.id == p.id;

  /// Medicamentos de la receta que siguen activos: son los que se pueden modificar desde ella.
  List<Medication> prescriptionMedications(Prescription p) => [
    for (final item in p.items)
      if (medicationById(item.medicationId) case final m? when m.isActive) m,
  ];

  /// Modifica la receta vigente: corrige diagnóstico e indicaciones, ajusta sus medicamentos
  /// (dosis, horarios, indicaciones, duración), agrega nuevos y suspende los que se quitan.
  /// Los cambios se aplican a los medicamentos, así que se ven al momento en la semana, el inventario
  /// y las recetas de los cuidadores. El inventario (existencia, umbral, precio) no se toca.
  String? updatePrescription(
    String id, {
    required String diagnosis,
    String instructions = '',
    List<Medication> edited = const [],
    List<Medication> added = const [],
    Set<String> removeIds = const {},
  }) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    final p = prescriptionById(id);
    if (p == null) return 'La receta ya no existe.';
    if (!canEditPrescription(p)) return 'Solo se puede modificar la receta vigente.';
    if (diagnosis.trim().isEmpty) return 'Escribe el diagnóstico.';
    if ([...edited, ...added].any((m) => m.name.trim().isEmpty)) return 'Todos los medicamentos necesitan nombre.';
    final keeps = prescriptionMedications(p).where((m) => !removeIds.contains(m.id)).toList();
    if (keeps.isEmpty && added.isEmpty) return 'La receta debe incluir al menos un medicamento.';

    final doctor = currentCaregiver!;
    final now = DateTime.now();
    for (final draft in edited) {
      final med = medicationById(draft.id);
      if (med == null || !med.isActive || removeIds.contains(med.id)) continue;
      med
        ..name = draft.name.trim()
        ..strength = draft.strength.trim()
        ..unitsPerDose = draft.unitsPerDose
        ..conditions = [...draft.conditions]
        ..notes = draft.notes.trim()
        ..schedules = [for (final s in draft.schedules) DoseSchedule.fromJson(s.toJson())]
        ..endsAt = draft.endsAt;
    }
    final suspendedNow = <String>[];
    for (final m in prescriptionMedications(p).where((m) => removeIds.contains(m.id))) {
      suspendedNow.add(m.fullName);
      _suspend(m.id, now);
    }
    final newMeds = <Medication>[];
    for (final draft in added) {
      final days = draft.treatmentDays;
      final med = draft.copy()
        ..name = draft.name.trim()
        ..strength = draft.strength.trim()
        ..createdAt = now
        ..prescribedBy = doctor.name;
      med.setTreatmentDays(days);
      data.medications.add(med);
      newMeds.add(med);
    }

    data.prescriptions[0] = Prescription(
      id: p.id,
      createdAt: p.createdAt,
      doctorName: p.doctorName,
      doctorLicense: p.doctorLicense,
      doctorSpecialty: p.doctorSpecialty,
      diagnosis: diagnosis.trim(),
      instructions: instructions.trim(),
      suspended: [...p.suspended, ...suspendedNow],
      updatedAt: now,
      updatedBy: doctor.name,
      items: [
        for (final item in p.items)
          if (medicationById(item.medicationId) case final m? when m.isActive)
            PrescriptionItem.fromMedication(m, isNew: item.isNew),
        for (final m in newMeds) PrescriptionItem.fromMedication(m, isNew: true),
      ],
    );
    _syncRefills();
    commit();
    rescheduleNotifications();
    return null;
  }

  String? updatePatient(Patient patient) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    if (patient.fullName.trim().isEmpty) return 'Escribe el nombre del paciente.';
    data.patient = patient;
    commit();
    return null;
  }

  String? addClinicalNote({
    required String reason,
    String bloodPressure = '',
    String glucose = '',
    String weight = '',
    String note = '',
  }) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    if (reason.trim().isEmpty && note.trim().isEmpty) return 'Escribe el motivo o la nota de la consulta.';
    data.clinicalNotes.insert(
      0,
      ClinicalNote(
        id: newId(),
        date: DateTime.now(),
        doctorName: currentCaregiver!.name,
        reason: reason.trim(),
        bloodPressure: bloodPressure.trim(),
        glucose: glucose.trim(),
        weight: weight.trim(),
        note: note.trim(),
      ),
    );
    commit();
    return null;
  }

  // ---------- Cuentas ----------
  // El médico da de alta a médicos y cuidadores administradores; el cuidador administrador, a los cuidadores.

  bool emailExists(String email, {String? except}) =>
      data.caregivers.any((c) => c.email.toLowerCase() == email.toLowerCase() && c.id != except);

  /// Edita una cuenta existente (nombre, nivel, turno, cédula). Las cuentas nuevas solo se crean
  /// aceptando una invitación, y nadie puede cambiar el correo ni la contraseña de otra persona.
  String? upsertCaregiver(Caregiver c) {
    final i = data.caregivers.indexWhere((x) => x.id == c.id);
    if (i < 0) return 'Las cuentas nuevas se crean con una invitación por correo.';
    final original = data.caregivers[i];
    if (!canManageAccount(original)) return 'No puedes editar esta cuenta.';
    if (!assignableRoles(isNew: false).contains(c.role)) {
      return isDoctor
          ? 'El médico da de alta médicos y cuidadores administradores; los cuidadores los agrega el administrador.'
          : 'Solo puedes administrar cuidadores.';
    }
    if (original.isDoctor && !c.isDoctor && activeDoctors.length <= 1) {
      return 'Debe quedar al menos un médico.';
    }
    data.caregivers[i] = c
      ..email = original.email
      ..passwordHash = original.passwordHash
      ..active = original.active;
    commit();
    return null;
  }

  // ---------- Invitaciones ----------
  // Quien invita solo escribe el correo. La persona invitada recibe un código de un solo uso
  // (vence en 72 horas) y crea su propia contraseña. Solo se guarda la huella del código.

  static const inviteValidity = Duration(hours: 72);
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sin 0/O ni 1/I para no confundir

  static String _newInviteCode() {
    final r = Random.secure();
    return List.generate(8, (_) => _codeAlphabet[r.nextInt(_codeAlphabet.length)]).join();
  }

  static String _inviteHash(String email, String code) =>
      sha256.convert(utf8.encode('invitacion|${email.trim().toLowerCase()}|${normalizeInviteCode(code)}')).toString();

  /// Comparación en tiempo constante para no dar pistas sobre el código.
  static bool _sameHash(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Solo el cuidador administrador invita por correo. El médico usa enlaces de registro.
  bool canInvite(UserRole role) =>
      isCaregiverAdmin && role == UserRole.caregiver;

  /// Invitaciones pendientes que la persona en sesión puede reenviar o cancelar.
  List<Invitation> get manageableInvitations =>
      data.invitations.where((i) => i.status == InvitationStatus.pending && canInvite(i.role)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Invitation? invitationById(String id) {
    for (final i in data.invitations) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// Crea la invitación y devuelve el código en claro. Es la única vez que se puede ver.
  InviteResult createInvitation(String email, UserRole role, {int? shiftStart, int? shiftEnd}) {
    if (!canInvite(role)) {
      return InviteResult.error(
        isDoctor
            ? 'El médico ya no envía invitaciones: usa un enlace de registro.'
            : 'Solo el cuidador administrador puede invitar cuidadores.',
      );
    }
    final mail = email.trim().toLowerCase();
    if (!isValidEmail(mail)) return InviteResult.error('Escribe un correo válido.');
    if (emailExists(mail)) return InviteResult.error('Ya existe una cuenta con ese correo.');
    final hasShift = role != UserRole.doctor && shiftStart != null && shiftEnd != null;
    if (hasShift && shiftEnd <= shiftStart) return InviteResult.error('La hora de fin debe ser posterior al inicio.');
    // Una invitación nueva al mismo correo anula las anteriores.
    for (final old in data.invitations.where((i) => i.email == mail && i.status == InvitationStatus.pending)) {
      old.status = InvitationStatus.revoked;
    }
    final code = _newInviteCode();
    final now = DateTime.now();
    final inv = Invitation(
      id: newId(),
      email: mail,
      role: role,
      codeHash: _inviteHash(mail, code),
      invitedBy: currentCaregiver!.name,
      createdAt: now,
      expiresAt: now.add(inviteValidity),
      shiftStart: hasShift ? shiftStart : null,
      shiftEnd: hasShift ? shiftEnd : null,
    );
    data.invitations.add(inv);
    commit();
    return InviteResult(inv, code);
  }

  /// Genera un código nuevo (el anterior deja de servir) y renueva el plazo.
  InviteResult resendInvitation(String id) {
    final inv = invitationById(id);
    if (inv == null || inv.status != InvitationStatus.pending) {
      return InviteResult.error('La invitación ya no está pendiente.');
    }
    if (!canInvite(inv.role)) return InviteResult.error('No puedes reenviar esta invitación.');
    final code = _newInviteCode();
    final now = DateTime.now();
    inv
      ..codeHash = _inviteHash(inv.email, code)
      ..createdAt = now
      ..expiresAt = now.add(inviteValidity)
      ..failedAttempts = 0;
    commit();
    return InviteResult(inv, code);
  }

  String? revokeInvitation(String id) {
    final inv = invitationById(id);
    if (inv == null || inv.status != InvitationStatus.pending) return 'La invitación ya no está pendiente.';
    if (!canInvite(inv.role)) return 'No puedes cancelar esta invitación.';
    inv.status = InvitationStatus.revoked;
    commit();
    return null;
  }

  /// Revisa el correo y el código. Tras 5 intentos fallidos la invitación deja de servir.
  InviteResult checkInvitation(String email, String code) {
    const wrong = 'Correo o código incorrectos.';
    final mail = email.trim().toLowerCase();
    Invitation? inv;
    for (final i in data.invitations) {
      if (i.email == mail && i.status == InvitationStatus.pending) inv = i;
    }
    if (inv == null) return InviteResult.error(wrong);
    if (inv.isExpired) return InviteResult.error('La invitación venció. Pide que te la reenvíen.');
    if (inv.failedAttempts >= 5) {
      return InviteResult.error('Demasiados intentos. Pide que te reenvíen la invitación.');
    }
    if (!_sameHash(inv.codeHash, _inviteHash(mail, code))) {
      inv.failedAttempts += 1;
      commit();
      return InviteResult.error(
        inv.failedAttempts >= 5 ? 'Demasiados intentos. Pide que te reenvíen la invitación.' : wrong,
      );
    }
    return InviteResult(inv, null);
  }

  /// La persona invitada crea su cuenta con su propia contraseña y entra a la app.
  String? acceptInvitation({
    required String email,
    required String code,
    required String name,
    required String password,
    required String confirm,
    String license = '',
    String specialty = '',
  }) {
    final check = checkInvitation(email, code);
    if (check.error != null) return check.error;
    final inv = check.invitation!;
    if (name.trim().isEmpty) return 'Escribe tu nombre completo.';
    final weak = validatePassword(password);
    if (weak != null) return weak;
    if (password != confirm) return 'Las contraseñas no coinciden.';
    if (inv.role == UserRole.doctor && license.trim().isEmpty) return 'Escribe tu cédula profesional.';
    if (emailExists(inv.email)) return 'Ya existe una cuenta con ese correo.';
    final account = Caregiver(
      id: newId(),
      name: name.trim(),
      email: inv.email,
      passwordHash: hashPassword(password, inv.email),
      role: inv.role,
      license: inv.role == UserRole.doctor ? license.trim() : '',
      specialty: inv.role == UserRole.doctor ? specialty.trim() : '',
      shiftStart: inv.shiftStart,
      shiftEnd: inv.shiftEnd,
    );
    data.caregivers.add(account);
    inv
      ..status = InvitationStatus.accepted
      ..acceptedAt = DateTime.now();
    data.sessionCaregiverId = account.id;
    commit();
    if (data.settings.pushEnabled) Notifications.requestPermission();
    return null;
  }

  /// Esquema propio de la app: un enlace cuidadofamiliar://app/invitacion?... abre la pantalla
  /// «Crear tu cuenta» con el correo y el código ya escritos.
  static const linkScheme = 'cuidadofamiliar';

  Uri invitationLink(Invitation inv, String code) => Uri(
    scheme: linkScheme,
    host: 'app',
    path: '/invitacion',
    queryParameters: {'correo': inv.email, 'codigo': normalizeInviteCode(code)},
  );

  /// Mensaje que comparte quien invita (WhatsApp, SMS, etc.) con el enlace de un solo uso.
  String invitationMessage(Invitation inv, String code) =>
      '${inv.invitedBy} te invitó a Dosis Compartida como ${roleLabel(inv.role).toLowerCase()}.\n\n'
      'Abre este enlace en tu teléfono para crear tu cuenta con tu propia contraseña:\n'
      '${invitationLink(inv, code)}\n\n'
      'El enlace solo funciona una vez y vence el ${fmtDateTime(inv.expiresAt)}.';

  static const _signupSecret = 'dosis-compartida-registro-v1';

  String _signupSignature({
    required UserRole role,
    required DateTime expiresAt,
    required int maxUses,
    required String invitedBy,
    required String nonce,
  }) => sha256
      .convert(
        utf8.encode(
          'registro|${role.name}|${expiresAt.millisecondsSinceEpoch}|$maxUses|$invitedBy|$nonce|$_signupSecret',
        ),
      )
      .toString();

  SignupLinkResult createSignupLink(UserRole role, {int maxUses = 5}) {
    final doctorLink = isDoctor && assignableRoles(isNew: true).contains(role);
    final adminLink = isCaregiverAdmin && role == UserRole.caregiver;
    if (!doctorLink && !adminLink) {
      return SignupLinkResult.error(
        isCaregiverAdmin
            ? 'El administrador solo puede crear enlaces de registro para cuidadores.'
            : 'Solo el médico y el cuidador administrador pueden crear enlaces de registro.',
      );
    }
    final uses = isCaregiverAdmin ? 1 : maxUses;
    if (uses < 1 || uses > 50) {
      return SignupLinkResult.error(
        'El número de altas debe estar entre 1 y 50.',
      );
    }
    final random = Random.secure();
    final nonce = List.generate(
      8,
      (_) => _codeAlphabet[random.nextInt(_codeAlphabet.length)],
    ).join();
    final expiresAt = DateTime.now().add(inviteValidity);
    final signature = _signupSignature(
      role: role,
      expiresAt: expiresAt,
      maxUses: uses,
      invitedBy: currentCaregiver!.name,
      nonce: nonce,
    );
    return SignupLinkResult(
      SignupLink(
        role: role,
        invitedBy: currentCaregiver!.name,
        expiresAt: expiresAt,
        maxUses: uses,
        nonce: nonce,
        signature: signature,
      ),
    );
  }

  Uri signupUri(SignupLink link) => Uri(
    scheme: linkScheme,
    host: 'app',
    path: '/registro',
    queryParameters: {
      'rol': link.role.name,
      'por': link.invitedBy,
      'exp': link.expiresAt.millisecondsSinceEpoch.toString(),
      'usos': link.maxUses.toString(),
      'nonce': link.nonce,
      'firma': link.signature,
    },
  );

  String signupMessage(SignupLink link) {
    final uses = link.maxUses == 1
        ? 'El enlace permite una sola alta'
        : 'El enlace permite hasta ${link.maxUses} altas';
    return '${link.invitedBy} te invitó a Dosis Compartida como ${roleLabel(link.role).toLowerCase()}.\n\n'
        'Abre este enlace en tu teléfono para crear tu cuenta con tu propio correo y contraseña:\n'
        '${signupUri(link)}\n\n'
        '$uses y vence el ${fmtDateTime(link.expiresAt)}.';
  }

  String? checkSignupLink(SignupLink link) {
    final signature = _signupSignature(
      role: link.role,
      expiresAt: link.expiresAt,
      maxUses: link.maxUses,
      invitedBy: link.invitedBy,
      nonce: link.nonce,
    );
    if (!_sameHash(signature, link.signature)) {
      return 'El enlace no es válido o fue modificado.';
    }
    if (link.isExpired) return 'Este enlace venció. Pide uno nuevo.';
    final used = data.signupLinkUses[link.id] ?? 0;
    if (used >= link.maxUses) {
      return 'Este enlace ya alcanzó el número de altas permitido.';
    }
    return null;
  }

  String? acceptSignupLink({
    required SignupLink link,
    required String email,
    required String name,
    required String password,
    required String confirm,
    String license = '',
    String specialty = '',
  }) {
    final check = checkSignupLink(link);
    if (check != null) return check;
    final mail = email.trim().toLowerCase();
    if (!isValidEmail(mail)) return 'Escribe un correo válido.';
    if (emailExists(mail)) return 'Ya existe una cuenta con ese correo.';
    if (name.trim().isEmpty) return 'Escribe tu nombre completo.';
    final weak = validatePassword(password);
    if (weak != null) return weak;
    if (password != confirm) return 'Las contraseñas no coinciden.';
    if (link.role == UserRole.doctor && license.trim().isEmpty) {
      return 'Escribe tu cédula profesional.';
    }
    final account = Caregiver(
      id: newId(),
      name: name.trim(),
      email: mail,
      passwordHash: hashPassword(password, mail),
      role: link.role,
      license: link.role == UserRole.doctor ? license.trim() : '',
      specialty: link.role == UserRole.doctor ? specialty.trim() : '',
    );
    data.caregivers.add(account);
    data.signupLinkUses[link.id] = (data.signupLinkUses[link.id] ?? 0) + 1;
    data.sessionCaregiverId = account.id;
    commit();
    if (data.settings.pushEnabled) Notifications.requestPermission();
    return null;
  }

  /// El médico nombra administrador a un cuidador que ya existe.
  String? promoteToCaregiverAdmin(String id) {
    final denied = _requireDoctor();
    if (denied != null) return denied;
    final i = data.caregivers.indexWhere((c) => c.id == id);
    if (i < 0 || !data.caregivers[i].active || data.caregivers[i].role != UserRole.caregiver) {
      return 'Solo se puede nombrar administrador a un cuidador activo.';
    }
    data.caregivers[i].role = UserRole.caregiverAdmin;
    commit();
    return null;
  }

  /// Devuelve un mensaje de error si no se puede dar de baja.
  String? deactivateCaregiver(String id) {
    final i = data.caregivers.indexWhere((c) => c.id == id);
    if (i < 0) return null;
    if (id == data.sessionCaregiverId) return 'No puedes darte de baja a ti mismo.';
    if (!canManageAccount(data.caregivers[i])) return 'No puedes dar de baja esta cuenta.';
    if (data.caregivers[i].isDoctor && activeDoctors.length <= 1) {
      return 'Debe quedar al menos un médico.';
    }
    data.caregivers[i].active = false;
    commit();
    return null;
  }

  // ---------- Datos de ejemplo ----------

  static AppData _seed() {
    final doctor = _demoDoctor();
    final ana = Caregiver(
      id: newId(),
      name: 'Ana Pérez',
      email: 'ana@correo.com',
      passwordHash: hashPassword('cuidado123', 'ana@correo.com'),
      role: UserRole.caregiverAdmin,
      shiftStart: 480,
      shiftEnd: 960,
    );
    final luis = Caregiver(
      id: newId(),
      name: 'Luis Morales',
      email: 'luis@correo.com',
      passwordHash: hashPassword('cuidado123', 'luis@correo.com'),
      shiftStart: 960,
      shiftEnd: 1440,
    );
    final sofia = Caregiver(
      id: newId(),
      name: 'Sofía Morales',
      email: 'sofia@correo.com',
      passwordHash: hashPassword('cuidado123', 'sofia@correo.com'),
    );

    final created = DateTime.now().subtract(const Duration(days: 30));
    final losartan = Medication(
      id: newId(),
      name: 'Losartán',
      strength: '50 mg',
      unitsPerDose: 1,
      stock: 5,
      threshold: 10,
      capacity: 30,
      createdAt: created,
      conditions: ['Tomar mucha agua'],
      notes: 'Tomar con un vaso grande de agua.',
      unitPrice: 4.5,
      prescribedBy: doctor.name,
      schedules: [
        DoseSchedule(id: newId(), minutes: 420, weekdays: {1, 2, 3, 4, 5, 6, 7}),
        DoseSchedule(id: newId(), minutes: 540, weekdays: {1, 2, 3, 4, 5}),
      ],
    );
    final metformina = Medication(
      id: newId(),
      name: 'Metformina',
      strength: '850 mg',
      unitsPerDose: 1,
      stock: 30,
      threshold: 10,
      capacity: 30,
      createdAt: created,
      conditions: ['Antes de comer'],
      notes: 'Tomar 30 minutos antes de comer.',
      unitPrice: 3,
      prescribedBy: doctor.name,
      schedules: [
        DoseSchedule(id: newId(), minutes: 780, weekdays: {1, 2, 3, 4, 5, 6, 7}),
      ],
    );
    final meds = [losartan, metformina];
    final prescription = Prescription(
      id: newId(),
      createdAt: created,
      doctorName: doctor.name,
      doctorLicense: doctor.license,
      doctorSpecialty: doctor.specialty,
      diagnosis: 'Hipertensión arterial sistémica y diabetes mellitus tipo 2',
      instructions: 'Dieta baja en sal y azúcares. Caminar 20 minutos al día. Cita de control en un mes.',
      items: [for (final m in meds) PrescriptionItem.fromMedication(m, isNew: true)],
    );
    final firstVisit = ClinicalNote(
      id: newId(),
      date: created,
      doctorName: doctor.name,
      reason: 'Control de presión arterial y glucosa',
      bloodPressure: '145/90',
      glucose: '168',
      weight: '74',
      note:
          'Paciente estable. Se inicia losartán y metformina. Se explica a la familia el registro de dosis en la app.',
    );

    // Historial de ejemplo de los últimos 30 días (con algunas dosis omitidas).
    final logs = <DoseLog>[];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (var offset = 1; offset <= 30; offset++) {
      final day = DateTime(today.year, today.month, today.day - offset);
      final slots = _slots(meds, day);
      for (var idx = 0; idx < slots.length; idx++) {
        if ((offset * 3 + idx) % 13 == 0) continue;
        final slot = slots[idx];
        final giver = (slot.schedule.minutes >= 480 && slot.schedule.minutes < 960) ? ana : luis;
        logs.add(
          DoseLog(
            id: newId(),
            medicationId: slot.med.id,
            medicationName: slot.med.fullName,
            scheduledAt: slot.date,
            recordedAt: slot.date.add(Duration(minutes: (offset + idx) % 6 + 1)),
            caregiverId: giver.id,
            caregiverName: giver.name,
            status: DoseLogStatus.administered,
          ),
        );
      }
    }

    return AppData(
      patient: Patient(
        fullName: 'José Morales',
        nickname: 'Don Pepe',
        age: 78,
        conditions: 'Hipertensión, diabetes tipo 2',
        allergies: ['Penicilina'],
        sex: 'Masculino',
        bloodType: 'O+',
        recordNumber: 'EXP-004512',
        background: 'Exfumador. Cirugía de cadera en 2019.',
      ),
      caregivers: [doctor, ana, luis, sofia],
      medications: meds,
      logs: logs,
      notes: [],
      pharmacy: Pharmacy(name: 'San José', email: 'farmacia@sanjose.example'),
      prescriptions: [prescription],
      clinicalNotes: [firstVisit],
    );
  }
}

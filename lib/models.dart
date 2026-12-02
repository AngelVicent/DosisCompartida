import 'package:intl/intl.dart';

// ---------- Formato ----------

String fmtMinutes(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

String fmtHm(DateTime d) => DateFormat('HH:mm').format(d);

String fmtDayMonth(DateTime d) => DateFormat('d MMM', 'es_MX').format(d);

String fmtDuration(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String firstName(String name) => name.trim().split(' ').first;

/// Orden de la fila de días: L M X J V S D (DateTime.weekday: lunes = 1 ... domingo = 7).
const weekdayOrder = <(String, int)>[('L', 1), ('M', 2), ('X', 3), ('J', 4), ('V', 5), ('S', 6), ('D', 7)];

String weekdaysSummary(Set<int> days) {
  if (days.length == 7) return 'Todos los días';
  return weekdayOrder.where((d) => days.contains(d.$2)).map((d) => d.$1).join(' ');
}

String plural(int n, String one, String many) => n == 1 ? one : many;

/// Fecha y hora completas, por ejemplo "mié 4 nov 2026 · 18:42".
String fmtDateTime(DateTime d) => '${DateFormat('EEE d MMM y', 'es_MX').format(d)} · ${fmtHm(d)}';

/// Día completo con mayúscula inicial, por ejemplo "Miércoles 4 de noviembre".
String fmtLongDay(DateTime d) {
  final s = DateFormat("EEEE d 'de' MMMM", 'es_MX').format(d);
  return s[0].toUpperCase() + s.substring(1);
}

String fmtDayMonthYear(DateTime d) => DateFormat('d MMM y', 'es_MX').format(d);

String fmtMoney(double amount, String currency) => '\$${amount.toStringAsFixed(2)} $currency';

/// Indicaciones frecuentes que se pueden marcar al dar de alta un medicamento.
const conditionPresets = <String>[
  'Antes de comer',
  'Después de comer',
  'Con alimentos',
  'En ayunas',
  'Tomar mucha agua',
  'Antes de dormir',
  'Evitar lácteos',
  'Evitar alcohol',
];

/// Extrae el usuario de PayPal.me de lo que escriba la persona (usuario o enlace completo).
/// Devuelve '' si está vacío y null si no es válido.
String? parsePayPalHandle(String input) {
  var s = input.trim();
  if (s.isEmpty) return '';
  s = s.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  s = s.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
  s = s.replaceFirst(RegExp(r'^(paypal\.me|paypal\.com/paypalme)/', caseSensitive: false), '');
  s = s.split(RegExp(r'[/?#]')).first.replaceAll('@', '');
  return RegExp(r'^[A-Za-z0-9]{1,30}$').hasMatch(s) ? s : null;
}

/// Días de calendario entre dos fechas, sin depender de la hora ni del horario de verano.
int calendarDaysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

const bloodTypes = <String>['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Las fuentes estándar del PDF solo admiten Latin-1 (acentos y ñ sí) y fallan con otros caracteres.
/// El teclado del iPhone cambia comillas y guiones por tipográficos, así que se convierten aquí.
String pdfSafe(String s) {
  const replacements = {
    '“': '"',
    '”': '"',
    '„': '"',
    '‘': "'",
    '’': "'",
    '‚': "'",
    '–': '-',
    '—': '-',
    '…': '...',
    '•': '·',
    '−': '-',
    ' ': ' ',
    ' ': ' ',
    ' ': ' ',
  };
  final out = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    out.write(replacements[ch] ?? (rune <= 0xFF ? ch : '?'));
  }
  return out.toString();
}

// ---------- Modelos ----------

/// Niveles de usuario:
/// - Médico: receta, expediente y alta de cuidadores administradores.
/// - Cuidador administrador: lo que hace un cuidador, más alta de cuidadores, farmacia y pago de reposiciones.
/// - Cuidador: registra dosis, notas de voz e inventario.
enum UserRole { doctor, caregiverAdmin, caregiver }

String roleLabel(UserRole r) => switch (r) {
  UserRole.doctor => 'Médico',
  UserRole.caregiverAdmin => 'Cuidador administrador',
  UserRole.caregiver => 'Cuidador',
};

String roleDescription(UserRole r) => switch (r) {
  UserRole.doctor => 'Receta, actualiza el expediente y da de alta a los cuidadores administradores.',
  UserRole.caregiverAdmin =>
    'Agrega a los demás cuidadores, configura la farmacia y autoriza y paga las reposiciones. También registra dosis.',
  UserRole.caregiver => 'Registra las dosis, las notas de voz y el inventario.',
};

/// Minúsculas y sin acentos, para comparar nombres con contraseñas.
String _fold(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñ';
  const to = 'aaaaaeeeeiiiiooooouuuun';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

/// Regla de contraseñas: al menos 8 caracteres, con una mayúscula, un número y un carácter especial,
/// y sin el nombre, el apellido ni el usuario del correo. Devuelve el error o null.
String? validatePassword(String p, {String name = '', String email = ''}) {
  if (p.length < 8) return 'La contraseña debe tener al menos 8 caracteres.';
  if (!RegExp(r'\p{Lu}', unicode: true).hasMatch(p)) return 'La contraseña debe incluir una letra mayúscula.';
  if (!RegExp(r'\d').hasMatch(p)) return 'La contraseña debe incluir un número.';
  if (!RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(p)) {
    return 'La contraseña debe incluir un carácter especial (por ejemplo ! # \$ % &).';
  }
  // Ni el nombre, ni el apellido, ni el usuario del correo (palabras de 3 letras o más).
  final folded = _fold(p);
  final words = <String>{
    for (final w in name.split(RegExp(r'\s+'))) _fold(w),
    _fold(email.split('@').first),
  }.where((w) => w.length >= 3);
  for (final w in words) {
    if (folded.contains(w)) return 'La contraseña no puede contener tu nombre, tu apellido ni tu correo.';
  }
  return null;
}

/// Texto de ayuda para los formularios de contraseña.
const passwordHint = 'Mínimo 8 caracteres, con mayúscula, número y carácter especial. Sin tu nombre ni apellido.';

bool isValidEmail(String e) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e.trim());

/// Código de invitación sin guiones ni espacios y en mayúsculas.
String normalizeInviteCode(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Lee el correo y el código de un enlace de invitación (cuidadofamiliar://app/invitacion?correo=...&codigo=...).
/// Devuelve null si el texto no es un enlace de invitación válido.
({String email, String code})? parseInvitationLink(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || !uri.path.endsWith('/invitacion')) return null;
  final email = uri.queryParameters['correo'] ?? '';
  final code = normalizeInviteCode(uri.queryParameters['codigo'] ?? '');
  if (!isValidEmail(email) || code.length != 8) return null;
  return (email: email.trim().toLowerCase(), code: code);
}

/// "ABCD2345" -> "ABCD-2345"
String formatInviteCode(String code) => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

UserRole _roleFromJson(Map<String, dynamic> j) {
  for (final r in UserRole.values) {
    if (j['role'] == r.name) return r;
  }
  // Versión anterior a los roles: el "Administrador" de la familia pasa a cuidador administrador.
  return j['isAdmin'] == true ? UserRole.caregiverAdmin : UserRole.caregiver;
}

/// Cuenta de usuario: médico, cuidador administrador o cuidador.
class Caregiver {
  Caregiver({
    required this.id,
    required this.name,
    required this.email,
    required this.passwordHash,
    this.role = UserRole.caregiver,
    this.license = '',
    this.specialty = '',
    this.shiftStart,
    this.shiftEnd,
    this.active = true,
  });

  String id;
  String name;
  String email;
  String passwordHash;
  UserRole role;
  String license; // cédula profesional (solo médicos)
  String specialty; // especialidad (solo médicos)
  int? shiftStart; // minutos desde medianoche
  int? shiftEnd;
  bool active;

  bool get isDoctor => role == UserRole.doctor;
  bool get isCaregiverAdmin => role == UserRole.caregiverAdmin;

  String? get shiftText =>
      (shiftStart != null && shiftEnd != null) ? '${fmtMinutes(shiftStart!)} a ${fmtMinutes(shiftEnd!)}' : null;

  bool isOnShift([DateTime? at]) {
    if (shiftStart == null || shiftEnd == null) return false;
    final d = at ?? DateTime.now();
    final m = d.hour * 60 + d.minute;
    return m >= shiftStart! && m < shiftEnd!;
  }

  Caregiver copy() => Caregiver.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'passwordHash': passwordHash,
    'role': role.name,
    'license': license,
    'specialty': specialty,
    'shiftStart': shiftStart,
    'shiftEnd': shiftEnd,
    'active': active,
  };

  factory Caregiver.fromJson(Map<String, dynamic> j) => Caregiver(
    id: j['id'],
    name: j['name'],
    email: j['email'],
    passwordHash: j['passwordHash'],
    role: _roleFromJson(j),
    license: j['license'] ?? '',
    specialty: j['specialty'] ?? '',
    shiftStart: j['shiftStart'],
    shiftEnd: j['shiftEnd'],
    active: j['active'] ?? true,
  );
}

/// Datos generales del expediente del paciente.
class Patient {
  Patient({
    required this.fullName,
    required this.nickname,
    required this.age,
    required this.conditions,
    required this.allergies,
    this.sex = '',
    this.bloodType = '',
    this.recordNumber = '',
    this.background = '',
  });

  String fullName;
  String nickname;
  int age;
  String conditions; // diagnósticos / padecimientos
  List<String> allergies;
  String sex;
  String bloodType;
  String recordNumber; // número de expediente del hospital
  String background; // antecedentes

  /// "78 años · Masculino · Sangre O+"
  String get summary =>
      ['$age años', if (sex.isNotEmpty) sex, if (bloodType.isNotEmpty) 'Sangre $bloodType'].join(' · ');

  Patient copy() => Patient.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'nickname': nickname,
    'age': age,
    'conditions': conditions,
    'allergies': allergies,
    'sex': sex,
    'bloodType': bloodType,
    'recordNumber': recordNumber,
    'background': background,
  };

  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
    fullName: j['fullName'],
    nickname: j['nickname'],
    age: j['age'],
    conditions: j['conditions'],
    allergies: List<String>.from(j['allergies']),
    sex: j['sex'] ?? '',
    bloodType: j['bloodType'] ?? '',
    recordNumber: j['recordNumber'] ?? '',
    background: j['background'] ?? '',
  );
}

class DoseSchedule {
  DoseSchedule({
    required this.id,
    required this.minutes,
    required this.weekdays,
    this.remindBefore = true,
    this.notifyAll = true,
  });

  String id;
  int minutes;
  Set<int> weekdays; // DateTime.weekday: lunes = 1 ... domingo = 7
  bool remindBefore;
  bool notifyAll;

  Map<String, dynamic> toJson() => {
    'id': id,
    'minutes': minutes,
    'weekdays': weekdays.toList(),
    'remindBefore': remindBefore,
    'notifyAll': notifyAll,
  };

  factory DoseSchedule.fromJson(Map<String, dynamic> j) => DoseSchedule(
    id: j['id'],
    minutes: j['minutes'],
    weekdays: Set<int>.from(j['weekdays']),
    remindBefore: j['remindBefore'] ?? true,
    notifyAll: j['notifyAll'] ?? true,
  );
}

class Medication {
  Medication({
    required this.id,
    required this.name,
    required this.strength,
    required this.unitsPerDose,
    required this.stock,
    required this.threshold,
    required this.capacity,
    required this.createdAt,
    required this.schedules,
    List<String>? conditions,
    this.notes = '',
    this.unitPrice = 0,
    this.endsAt,
    this.prescribedBy = '',
  }) : conditions = conditions ?? <String>[];

  String id;
  String name;
  String strength;
  int unitsPerDose;
  int stock;
  int threshold;
  int capacity;
  DateTime createdAt;
  List<DoseSchedule> schedules;
  List<String> conditions; // antes de comer, tomar agua, antes de dormir...
  String notes; // otras indicaciones en texto libre
  double unitPrice; // precio por tableta, para calcular la reposición
  DateTime? endsAt; // fin del tratamiento (null = continuo); también se usa al suspenderlo
  String prescribedBy; // médico que lo recetó

  bool get hasInstructions => conditions.isNotEmpty || notes.trim().isNotEmpty;

  bool isActiveOn(DateTime d) => endsAt == null || d.isBefore(endsAt!);
  bool get isActive => isActiveOn(DateTime.now());

  /// Días de tratamiento desde que se recetó (0 = continuo).
  int get treatmentDays => endsAt == null ? 0 : calendarDaysBetween(createdAt, endsAt!);

  void setTreatmentDays(int days) {
    endsAt = days <= 0 ? null : DateTime(createdAt.year, createdAt.month, createdAt.day + days);
  }

  String get durationText {
    final end = endsAt;
    if (end == null) return 'Tratamiento continuo';
    final lastDay = DateTime(end.year, end.month, end.day - 1);
    return '${plural(treatmentDays, '1 día', '$treatmentDays días')} · hasta el ${fmtDayMonthYear(lastDay)}';
  }

  String get doseText => plural(unitsPerDose, '1 tableta', '$unitsPerDose tabletas');

  /// "07:00 (Todos los días) · 21:00 (L M X J V)"
  String get scheduleText {
    final sorted = [...schedules]..sort((a, b) => a.minutes.compareTo(b.minutes));
    return sorted.map((s) => '${fmtMinutes(s.minutes)} (${weekdaysSummary(s.weekdays)})').join(' · ');
  }

  String get instructionsText => [...conditions, if (notes.trim().isNotEmpty) notes.trim()].join('. ');
  bool get isLow => stock <= threshold;
  String get fullName => strength.isEmpty ? name : '$name $strength';
  double get stockProgress => capacity > 0 ? (stock / capacity).clamp(0.0, 1.0).toDouble() : 0;

  Medication copy() => Medication.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'strength': strength,
    'unitsPerDose': unitsPerDose,
    'stock': stock,
    'threshold': threshold,
    'capacity': capacity,
    'createdAt': createdAt.toIso8601String(),
    'schedules': schedules.map((s) => s.toJson()).toList(),
    'conditions': conditions,
    'notes': notes,
    'unitPrice': unitPrice,
    'endsAt': endsAt?.toIso8601String(),
    'prescribedBy': prescribedBy,
  };

  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
    id: j['id'],
    name: j['name'],
    strength: j['strength'],
    unitsPerDose: j['unitsPerDose'],
    stock: j['stock'],
    threshold: j['threshold'],
    capacity: j['capacity'],
    createdAt: DateTime.parse(j['createdAt']),
    schedules: (j['schedules'] as List).map((s) => DoseSchedule.fromJson(Map<String, dynamic>.from(s))).toList(),
    conditions: List<String>.from(j['conditions'] ?? []),
    notes: j['notes'] ?? '',
    unitPrice: (j['unitPrice'] ?? 0).toDouble(),
    endsAt: j['endsAt'] == null ? null : DateTime.parse(j['endsAt']),
    prescribedBy: j['prescribedBy'] ?? '',
  );
}

/// Renglón de una receta: copia de cómo quedó el medicamento al emitirla.
class PrescriptionItem {
  PrescriptionItem({
    required this.medicationId,
    required this.name,
    required this.dose,
    required this.schedule,
    required this.duration,
    required this.instructions,
    this.isNew = true,
  });

  final String medicationId;
  final String name;
  final String dose;
  final String schedule;
  final String duration;
  final String instructions;
  final bool isNew; // false = medicamento que continúa de una receta anterior

  factory PrescriptionItem.fromMedication(Medication m, {required bool isNew}) => PrescriptionItem(
    medicationId: m.id,
    name: m.fullName,
    dose: m.doseText,
    schedule: m.scheduleText,
    duration: m.durationText,
    instructions: m.instructionsText,
    isNew: isNew,
  );

  Map<String, dynamic> toJson() => {
    'medicationId': medicationId,
    'name': name,
    'dose': dose,
    'schedule': schedule,
    'duration': duration,
    'instructions': instructions,
    'isNew': isNew,
  };

  factory PrescriptionItem.fromJson(Map<String, dynamic> j) => PrescriptionItem(
    medicationId: j['medicationId'],
    name: j['name'],
    dose: j['dose'] ?? '',
    schedule: j['schedule'] ?? '',
    duration: j['duration'] ?? '',
    instructions: j['instructions'] ?? '',
    isNew: j['isNew'] ?? true,
  );
}

/// Receta médica emitida por el médico. La receta vigente (la más reciente) se puede modificar;
/// queda registrado cuándo y quién la modificó.
class Prescription {
  Prescription({
    required this.id,
    required this.createdAt,
    required this.doctorName,
    required this.doctorLicense,
    required this.doctorSpecialty,
    required this.diagnosis,
    required this.items,
    this.instructions = '',
    this.suspended = const [],
    this.updatedAt,
    this.updatedBy = '',
  });

  final String id;
  final DateTime createdAt;
  final String doctorName;
  final String doctorLicense;
  final String doctorSpecialty;
  final String diagnosis;
  final List<PrescriptionItem> items;
  final String instructions; // indicaciones generales (dieta, próxima cita...)
  final List<String> suspended; // medicamentos que se suspendieron con esta receta
  final DateTime? updatedAt; // última modificación (null = tal como se emitió)
  final String updatedBy;

  bool get wasModified => updatedAt != null;

  /// Fecha del último cambio: emisión o modificación.
  DateTime get lastChange => updatedAt ?? createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'doctorName': doctorName,
    'doctorLicense': doctorLicense,
    'doctorSpecialty': doctorSpecialty,
    'diagnosis': diagnosis,
    'items': items.map((i) => i.toJson()).toList(),
    'instructions': instructions,
    'suspended': suspended,
    'updatedAt': updatedAt?.toIso8601String(),
    'updatedBy': updatedBy,
  };

  factory Prescription.fromJson(Map<String, dynamic> j) => Prescription(
    id: j['id'],
    createdAt: DateTime.parse(j['createdAt']),
    doctorName: j['doctorName'] ?? '',
    doctorLicense: j['doctorLicense'] ?? '',
    doctorSpecialty: j['doctorSpecialty'] ?? '',
    diagnosis: j['diagnosis'] ?? '',
    items: (j['items'] as List? ?? []).map((e) => PrescriptionItem.fromJson(Map<String, dynamic>.from(e))).toList(),
    instructions: j['instructions'] ?? '',
    suspended: List<String>.from(j['suspended'] ?? []),
    updatedAt: j['updatedAt'] == null ? null : DateTime.parse(j['updatedAt']),
    updatedBy: j['updatedBy'] ?? '',
  );
}

/// Nota de consulta (evolución) que el médico agrega al expediente.
class ClinicalNote {
  ClinicalNote({
    required this.id,
    required this.date,
    required this.doctorName,
    required this.reason,
    this.bloodPressure = '',
    this.glucose = '',
    this.weight = '',
    this.note = '',
  });

  final String id;
  final DateTime date;
  final String doctorName;
  final String reason; // motivo de la consulta
  final String bloodPressure; // por ejemplo 130/80
  final String glucose; // mg/dL
  final String weight; // kg
  final String note; // exploración, plan, indicaciones

  List<String> get vitals => [
    if (bloodPressure.isNotEmpty) 'TA $bloodPressure',
    if (glucose.isNotEmpty) 'Glucosa $glucose mg/dL',
    if (weight.isNotEmpty) 'Peso $weight kg',
  ];

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'doctorName': doctorName,
    'reason': reason,
    'bloodPressure': bloodPressure,
    'glucose': glucose,
    'weight': weight,
    'note': note,
  };

  factory ClinicalNote.fromJson(Map<String, dynamic> j) => ClinicalNote(
    id: j['id'],
    date: DateTime.parse(j['date']),
    doctorName: j['doctorName'] ?? '',
    reason: j['reason'] ?? '',
    bloodPressure: j['bloodPressure'] ?? '',
    glucose: j['glucose'] ?? '',
    weight: j['weight'] ?? '',
    note: j['note'] ?? '',
  );
}

enum DoseLogStatus { administered, omitted }

class DoseLog {
  DoseLog({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    required this.scheduledAt,
    required this.recordedAt,
    this.caregiverId,
    required this.caregiverName,
    required this.status,
    this.possibleDuplicate = false,
    this.voiceNoteId,
  });

  String id;
  String medicationId;
  String medicationName;
  DateTime scheduledAt;
  DateTime recordedAt;
  String? caregiverId;
  String caregiverName;
  DoseLogStatus status;
  bool possibleDuplicate;
  String? voiceNoteId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'medicationId': medicationId,
    'medicationName': medicationName,
    'scheduledAt': scheduledAt.toIso8601String(),
    'recordedAt': recordedAt.toIso8601String(),
    'caregiverId': caregiverId,
    'caregiverName': caregiverName,
    'status': status.name,
    'possibleDuplicate': possibleDuplicate,
    'voiceNoteId': voiceNoteId,
  };

  factory DoseLog.fromJson(Map<String, dynamic> j) => DoseLog(
    id: j['id'],
    medicationId: j['medicationId'],
    medicationName: j['medicationName'],
    scheduledAt: DateTime.parse(j['scheduledAt']),
    recordedAt: DateTime.parse(j['recordedAt']),
    caregiverId: j['caregiverId'],
    caregiverName: j['caregiverName'],
    status: DoseLogStatus.values.byName(j['status']),
    possibleDuplicate: j['possibleDuplicate'] ?? false,
    voiceNoteId: j['voiceNoteId'],
  );
}

class VoiceNote {
  VoiceNote({
    required this.id,
    required this.fileName,
    required this.date,
    required this.durationMs,
    required this.caregiverName,
    this.text = '',
  });

  String id;
  String fileName;
  DateTime date;
  int durationMs;
  String caregiverName;
  String text;

  Duration get duration => Duration(milliseconds: durationMs);

  Map<String, dynamic> toJson() => {
    'id': id,
    'fileName': fileName,
    'date': date.toIso8601String(),
    'durationMs': durationMs,
    'caregiverName': caregiverName,
    'text': text,
  };

  factory VoiceNote.fromJson(Map<String, dynamic> j) => VoiceNote(
    id: j['id'],
    fileName: j['fileName'],
    date: DateTime.parse(j['date']),
    durationMs: j['durationMs'],
    caregiverName: j['caregiverName'],
    text: j['text'] ?? '',
  );
}

class Pharmacy {
  Pharmacy({required this.name, required this.email, this.paypalHandle = '', this.currency = 'MXN'});
  String name;
  String email;
  String paypalHandle; // usuario de PayPal.me de la farmacia (único método de pago)
  String currency;

  bool get hasPayPal => paypalHandle.isNotEmpty;

  Map<String, dynamic> toJson() => {'name': name, 'email': email, 'paypalHandle': paypalHandle, 'currency': currency};
  factory Pharmacy.fromJson(Map<String, dynamic> j) => Pharmacy(
    name: j['name'],
    email: j['email'],
    paypalHandle: j['paypalHandle'] ?? '',
    currency: j['currency'] ?? 'MXN',
  );
}

enum RefillStatus { pending, awaitingPayment, paid, ordered, received, rejected }

/// Solicitud de reposición: se crea sola al llegar al umbral y un cuidador debe autorizarla y pagarla.
class RefillRequest {
  RefillRequest({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    required this.quantity,
    required this.amount,
    required this.currency,
    required this.createdAt,
    this.status = RefillStatus.pending,
    this.authorizedBy,
    this.authorizedAt,
    this.paidAt,
    this.orderedAt,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  String id;
  String medicationId;
  String medicationName;
  int quantity;
  double amount;
  String currency;
  DateTime createdAt;
  RefillStatus status;
  String? authorizedBy;
  DateTime? authorizedAt;
  DateTime? paidAt;
  DateTime? orderedAt;
  DateTime updatedAt;

  bool get isOpen => status != RefillStatus.received && status != RefillStatus.rejected;

  static String? _iso(DateTime? d) => d?.toIso8601String();
  static DateTime? _date(dynamic s) => s == null ? null : DateTime.parse(s as String);

  Map<String, dynamic> toJson() => {
    'id': id,
    'medicationId': medicationId,
    'medicationName': medicationName,
    'quantity': quantity,
    'amount': amount,
    'currency': currency,
    'createdAt': createdAt.toIso8601String(),
    'status': status.name,
    'authorizedBy': authorizedBy,
    'authorizedAt': _iso(authorizedAt),
    'paidAt': _iso(paidAt),
    'orderedAt': _iso(orderedAt),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory RefillRequest.fromJson(Map<String, dynamic> j) => RefillRequest(
    id: j['id'],
    medicationId: j['medicationId'],
    medicationName: j['medicationName'],
    quantity: j['quantity'],
    amount: (j['amount'] ?? 0).toDouble(),
    currency: j['currency'] ?? 'MXN',
    createdAt: DateTime.parse(j['createdAt']),
    status: RefillStatus.values.byName(j['status']),
    authorizedBy: j['authorizedBy'],
    authorizedAt: _date(j['authorizedAt']),
    paidAt: _date(j['paidAt']),
    orderedAt: _date(j['orderedAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

enum InvitationStatus { pending, accepted, revoked }

/// Invitación para darse de alta. Quien invita solo escribe el correo; la persona invitada crea su
/// propia contraseña con el código que le llega. El código no se guarda: solo su huella (hash).
class Invitation {
  Invitation({
    required this.id,
    required this.email,
    required this.role,
    required this.codeHash,
    required this.invitedBy,
    required this.createdAt,
    required this.expiresAt,
    this.shiftStart,
    this.shiftEnd,
    this.status = InvitationStatus.pending,
    this.failedAttempts = 0,
    this.acceptedAt,
  });

  String id;
  String email;
  UserRole role;
  String codeHash;
  String invitedBy;
  DateTime createdAt;
  DateTime expiresAt;
  int? shiftStart;
  int? shiftEnd;
  InvitationStatus status;
  int failedAttempts;
  DateTime? acceptedAt;

  bool get isExpired => !DateTime.now().isBefore(expiresAt);

  /// Se puede usar: pendiente, sin vencer y sin demasiados intentos fallidos.
  bool get isUsable => status == InvitationStatus.pending && !isExpired && failedAttempts < 5;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'role': role.name,
    'codeHash': codeHash,
    'invitedBy': invitedBy,
    'createdAt': createdAt.toIso8601String(),
    'expiresAt': expiresAt.toIso8601String(),
    'shiftStart': shiftStart,
    'shiftEnd': shiftEnd,
    'status': status.name,
    'failedAttempts': failedAttempts,
    'acceptedAt': acceptedAt?.toIso8601String(),
  };

  factory Invitation.fromJson(Map<String, dynamic> j) => Invitation(
    id: j['id'],
    email: j['email'],
    role: _roleFromJson(j),
    codeHash: j['codeHash'],
    invitedBy: j['invitedBy'] ?? '',
    createdAt: DateTime.parse(j['createdAt']),
    expiresAt: DateTime.parse(j['expiresAt']),
    shiftStart: j['shiftStart'],
    shiftEnd: j['shiftEnd'],
    status: InvitationStatus.values.byName(j['status'] ?? 'pending'),
    failedAttempts: j['failedAttempts'] ?? 0,
    acceptedAt: j['acceptedAt'] == null ? null : DateTime.parse(j['acceptedAt']),
  );
}

class AppSettings {
  AppSettings({this.textSizeIndex = 3, this.highContrast = false, this.pushEnabled = true});
  int textSizeIndex;
  bool highContrast;
  bool pushEnabled;

  Map<String, dynamic> toJson() => {
    'textSizeIndex': textSizeIndex,
    'highContrast': highContrast,
    'pushEnabled': pushEnabled,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    textSizeIndex: j['textSizeIndex'] ?? 3,
    highContrast: j['highContrast'] ?? false,
    pushEnabled: j['pushEnabled'] ?? true,
  );
}

/// Aviso de seguridad: la cuenta se bloqueó por varios intentos fallidos de acceso.
/// El dueño lo ve al volver a entrar y decide si fue él o si debe cambiar su contraseña.
class SecurityAlert {
  SecurityAlert({
    required this.id,
    required this.email,
    required this.at,
    required this.attempts,
    this.resolved = false,
  });

  final String id;
  final String email;
  final DateTime at;
  final int attempts;
  bool resolved;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'at': at.toIso8601String(),
    'attempts': attempts,
    'resolved': resolved,
  };

  factory SecurityAlert.fromJson(Map<String, dynamic> j) => SecurityAlert(
    id: j['id'],
    email: j['email'],
    at: DateTime.parse(j['at']),
    attempts: j['attempts'] ?? 0,
    resolved: j['resolved'] ?? false,
  );
}

class LoginAttempt {
  LoginAttempt({this.failed = 0, this.lockedUntil});
  int failed;
  DateTime? lockedUntil;

  Map<String, dynamic> toJson() => {'failed': failed, 'lockedUntil': lockedUntil?.toIso8601String()};
  factory LoginAttempt.fromJson(Map<String, dynamic> j) => LoginAttempt(
    failed: j['failed'] ?? 0,
    lockedUntil: j['lockedUntil'] == null ? null : DateTime.parse(j['lockedUntil']),
  );
}

class AppData {
  AppData({
    required this.patient,
    required this.caregivers,
    required this.medications,
    required this.logs,
    required this.notes,
    required this.pharmacy,
    List<RefillRequest>? refills,
    List<Prescription>? prescriptions,
    List<ClinicalNote>? clinicalNotes,
    List<Invitation>? invitations,
    List<SecurityAlert>? securityAlerts,
    AppSettings? settings,
    Map<String, LoginAttempt>? attempts,
    this.sessionCaregiverId,
  }) : refills = refills ?? [],
       prescriptions = prescriptions ?? [],
       clinicalNotes = clinicalNotes ?? [],
       invitations = invitations ?? [],
       securityAlerts = securityAlerts ?? [],
       settings = settings ?? AppSettings(),
       attempts = attempts ?? {};

  Patient patient;
  List<Caregiver> caregivers; // cuentas: médicos y cuidadores
  List<Medication> medications;
  List<DoseLog> logs;
  List<VoiceNote> notes;
  Pharmacy pharmacy;
  List<RefillRequest> refills;
  List<Prescription> prescriptions; // la más reciente primero
  List<ClinicalNote> clinicalNotes; // la más reciente primero
  List<Invitation> invitations;
  List<SecurityAlert> securityAlerts;
  AppSettings settings;
  Map<String, LoginAttempt> attempts;
  String? sessionCaregiverId;

  Map<String, dynamic> toJson() => {
    'patient': patient.toJson(),
    'caregivers': caregivers.map((c) => c.toJson()).toList(),
    'medications': medications.map((m) => m.toJson()).toList(),
    'logs': logs.map((l) => l.toJson()).toList(),
    'notes': notes.map((n) => n.toJson()).toList(),
    'pharmacy': pharmacy.toJson(),
    'refills': refills.map((r) => r.toJson()).toList(),
    'prescriptions': prescriptions.map((p) => p.toJson()).toList(),
    'clinicalNotes': clinicalNotes.map((n) => n.toJson()).toList(),
    'invitations': invitations.map((i) => i.toJson()).toList(),
    'securityAlerts': securityAlerts.map((a) => a.toJson()).toList(),
    'settings': settings.toJson(),
    'attempts': attempts.map((k, v) => MapEntry(k, v.toJson())),
    'sessionCaregiverId': sessionCaregiverId,
  };

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
    patient: Patient.fromJson(Map<String, dynamic>.from(j['patient'])),
    caregivers: (j['caregivers'] as List).map((e) => Caregiver.fromJson(Map<String, dynamic>.from(e))).toList(),
    medications: (j['medications'] as List).map((e) => Medication.fromJson(Map<String, dynamic>.from(e))).toList(),
    logs: (j['logs'] as List).map((e) => DoseLog.fromJson(Map<String, dynamic>.from(e))).toList(),
    notes: (j['notes'] as List).map((e) => VoiceNote.fromJson(Map<String, dynamic>.from(e))).toList(),
    pharmacy: Pharmacy.fromJson(Map<String, dynamic>.from(j['pharmacy'])),
    refills: (j['refills'] as List? ?? []).map((e) => RefillRequest.fromJson(Map<String, dynamic>.from(e))).toList(),
    prescriptions: (j['prescriptions'] as List? ?? [])
        .map((e) => Prescription.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    clinicalNotes: (j['clinicalNotes'] as List? ?? [])
        .map((e) => ClinicalNote.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    invitations: (j['invitations'] as List? ?? [])
        .map((e) => Invitation.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    securityAlerts: (j['securityAlerts'] as List? ?? [])
        .map((e) => SecurityAlert.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    settings: AppSettings.fromJson(Map<String, dynamic>.from(j['settings'] ?? {})),
    attempts: (j['attempts'] as Map? ?? {}).map(
      (k, v) => MapEntry(k as String, LoginAttempt.fromJson(Map<String, dynamic>.from(v))),
    ),
    sessionCaregiverId: j['sessionCaregiverId'],
  );
}

// ---------- Tipos derivados ----------

class DoseSlot {
  DoseSlot(this.med, this.schedule, this.date);
  final Medication med;
  final DoseSchedule schedule;
  final DateTime date;
  String get id => '${med.id}-${schedule.id}-${date.millisecondsSinceEpoch}';
}

enum DoseStatus { pending, late, administered, omitted }

class HistoryEntry {
  HistoryEntry(this.id, this.date, this.medName, this.status, this.duplicate, this.caregiver);
  final String id;
  final DateTime date;
  final String medName;
  final DoseLogStatus status;
  final bool duplicate;
  final String? caregiver;
}

class DayCompliance {
  DayCompliance(this.date, this.ratio);
  final DateTime date;
  final double ratio;
}

class HistoryResult {
  HistoryResult(this.entries, this.days, this.done, this.total);
  final List<HistoryEntry> entries;
  final List<DayCompliance> days;
  final int done;
  final int total;
  int get percent => total > 0 ? (done / total * 100).round() : 0;
}

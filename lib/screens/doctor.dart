import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'family.dart' show PatientEditScreen;
import 'medications.dart' show MedicationEditor;

// ---------- Piezas compartidas del expediente ----------

class PatientHeader extends StatelessWidget {
  const PatientHeader({super.key, required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    return PhotoBanner(
      image: AppImages.care,
      height: 140,
      alignment: const Alignment(0.6, -0.4),
      title: patient.fullName,
      subtitle: [patient.summary, if (patient.recordNumber.isNotEmpty) 'Exp. ${patient.recordNumber}'].join(' · '),
    );
  }
}

class AllergiesCard extends StatelessWidget {
  const AllergiesCard({super.key, required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final allergies = patient.allergies;
    return CardBox(
      kind: allergies.isEmpty ? CardKind.plain : CardKind.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.alert),
              SizedBox(width: 6),
              Text('Alergias', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 6),
          if (allergies.isEmpty)
            const Text('Sin alergias registradas')
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final a in allergies) Pill(a, kind: PillKind.bad)]),
        ],
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock(this.title, this.text);
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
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
          Text(text.trim().isEmpty ? 'Sin registrar' : text.trim()),
        ],
      ),
    ),
  );
}

// ---------- Expediente (pestaña "Paciente" del médico) ----------

class RecordScreen extends StatelessWidget {
  const RecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final p = store.data.patient;
    final now = DateTime.now();
    final week = store.history(DateTime(now.year, now.month, now.day - 6), now);
    final notes = store.data.clinicalNotes;

    return Scaffold(
      appBar: AppBar(title: Text('Expediente · ${p.nickname}')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PatientHeader(patient: p),
          const SizedBox(height: 12),
          AllergiesCard(patient: p),
          const SizedBox(height: 12),
          _InfoBlock('Diagnósticos y padecimientos', p.conditions),
          _InfoBlock('Antecedentes', p.background),
          CardBox(
            kind: week.total == 0 || week.percent >= 80 ? CardKind.success : CardKind.warning,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Apego al tratamiento · últimos 7 días', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                Text(
                  week.total > 0 ? '${week.percent} %' : '-',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${week.done} de ${week.total} dosis administradas por los cuidadores',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            'Editar expediente',
            kind: BtnKind.secondary,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PatientEditScreen()),
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Notas de consulta'),
          AppButton(
            '+ Nueva nota de consulta',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ClinicalNoteEditor()),
            ),
          ),
          const SizedBox(height: 12),
          if (notes.isEmpty) const EmptyHint('Aún no hay notas de consulta.'),
          for (final n in notes) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ClinicalNoteCard(n)),
        ],
      ),
    );
  }
}

class _ClinicalNoteCard extends StatelessWidget {
  const _ClinicalNoteCard(this.note);
  final ClinicalNote note;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(fmtDateTime(note.date), style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
          if (note.reason.isNotEmpty)
            Text(note.reason, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (note.vitals.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final v in note.vitals) Pill(v)]),
          ],
          if (note.note.isNotEmpty) ...[const SizedBox(height: 6), Text(note.note)],
          const SizedBox(height: 4),
          Text(note.doctorName, style: TextStyle(fontSize: 12, color: AppTheme.textSoft)),
        ],
      ),
    );
  }
}

class ClinicalNoteEditor extends StatefulWidget {
  const ClinicalNoteEditor({super.key});

  @override
  State<ClinicalNoteEditor> createState() => _ClinicalNoteEditorState();
}

class _ClinicalNoteEditorState extends State<ClinicalNoteEditor> {
  final _reason = TextEditingController();
  final _pressure = TextEditingController();
  final _glucose = TextEditingController();
  final _weight = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_reason, _pressure, _glucose, _weight, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final error = context.read<AppStore>().addClinicalNote(
      reason: _reason.text,
      bloodPressure: _pressure.text,
      glucose: _glucose.text,
      weight: _weight.text,
      note: _note.text,
    );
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
        title: const Text('Nota de consulta'),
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
          Text(fmtDateTime(DateTime.now()), style: TextStyle(color: AppTheme.textSoft)),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            decoration: const InputDecoration(labelText: 'Motivo de la consulta'),
          ),
          const SizedBox(height: 14),
          const SectionTitle('Signos vitales (opcional)'),
          TextField(
            controller: _pressure,
            keyboardType: TextInputType.datetime,
            decoration: const InputDecoration(labelText: 'Presión arterial', hintText: '120/80'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _glucose,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Glucosa (mg/dL)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _weight,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Peso (kg)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            minLines: 4,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Exploración, diagnóstico y plan', alignLabelWithHint: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          AppButton('Guardar nota', onPressed: _save),
        ],
      ),
    );
  }
}

// ---------- Recetas y tratamiento actual (pestaña "Recetas" del médico) ----------

class TreatmentScreen extends StatelessWidget {
  const TreatmentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final active = store.activeMedications;
    final prescriptions = store.data.prescriptions;

    return Scaffold(
      appBar: AppBar(title: Text('Recetas · ${store.data.patient.nickname}')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PhotoBanner(
            image: AppImages.hands,
            height: 150,
            alignment: const Alignment(0, -0.2),
            title: 'Tratamiento de ${store.data.patient.nickname}',
            subtitle:
                '${plural(active.length, '1 medicamento activo', '${active.length} medicamentos activos')}'
                '${prescriptions.isEmpty ? '' : ' · receta del ${fmtDayMonth(prescriptions.first.createdAt)}'}',
          ),
          const SizedBox(height: 14),
          AppButton(
            '+ Nueva receta',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PrescriptionEditor()),
            ),
          ),
          if (prescriptions.isNotEmpty) ...[
            const SizedBox(height: 8),
            AppButton(
              'Modificar receta vigente',
              kind: BtnKind.secondary,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => PrescriptionEditor(prescriptionId: prescriptions.first.id),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const SectionTitle('Tratamiento actual'),
          if (active.isEmpty) const EmptyHint('Sin medicamentos activos. Emite una receta para comenzar.'),
          for (final med in active) Padding(padding: const EdgeInsets.only(bottom: 12), child: _TreatmentCard(med)),
          const SizedBox(height: 8),
          const SectionTitle('Recetas emitidas'),
          if (prescriptions.isEmpty) const EmptyHint('Todavía no se ha emitido ninguna receta.'),
          for (final p in prescriptions)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: PrescriptionCard(p)),
        ],
      ),
    );
  }
}

class _TreatmentCard extends StatelessWidget {
  const _TreatmentCard(this.med);
  final Medication med;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => MedicationEditor(isNew: false, draft: med.copy()))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(med.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              Pill(
                med.isLow ? 'Quedan ${med.stock}' : '${med.stock} tab',
                kind: med.isLow ? PillKind.warn : PillKind.neutral,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('${med.doseText} · ${med.scheduleText}'),
          Text(med.durationText, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
          InstructionsBox(med, title: 'Indicaciones'),
          const SizedBox(height: 6),
          Text(
            'Toca para ajustar la dosis, el horario o suspenderlo',
            style: TextStyle(fontSize: 12, color: AppTheme.textSoft),
          ),
        ],
      ),
    );
  }
}

class PrescriptionCard extends StatelessWidget {
  const PrescriptionCard(this.prescription, {super.key});
  final Prescription prescription;

  @override
  Widget build(BuildContext context) {
    final p = prescription;
    return CardBox(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => PrescriptionDetailScreen(prescriptionId: p.id))),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_outlined, color: AppTheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fmtDateTime(p.createdAt), style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                Text(p.diagnosis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text(
                  '${plural(p.items.length, '1 medicamento', '${p.items.length} medicamentos')} · ${p.doctorName}'
                  '${p.wasModified ? ' · modificada ${fmtDayMonth(p.updatedAt!)}' : ''}',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppTheme.textSoft),
        ],
      ),
    );
  }
}

// ---------- Nueva receta / modificar la receta vigente ----------

/// Sin [prescriptionId] emite una receta nueva. Con [prescriptionId] modifica la receta vigente:
/// sus medicamentos se ajustan, se agregan o se suspenden y el cambio se ve en todas las vistas.
class PrescriptionEditor extends StatefulWidget {
  const PrescriptionEditor({super.key, this.prescriptionId});
  final String? prescriptionId;

  @override
  State<PrescriptionEditor> createState() => _PrescriptionEditorState();
}

class _PrescriptionEditorState extends State<PrescriptionEditor> {
  final _diagnosis = TextEditingController();
  final _instructions = TextEditingController();
  final List<Medication> _new = [];
  final Set<String> _suspend = {}; // nueva receta: medicamentos actuales que se suspenden
  List<Medication> _current = []; // modificación: copias editables de los medicamentos de la receta
  final Set<String> _remove = {}; // modificación: medicamentos que se quitan (se suspenden)
  String? _error;

  bool get _editing => widget.prescriptionId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      final store = context.read<AppStore>();
      final p = store.prescriptionById(widget.prescriptionId!);
      if (p != null) {
        _diagnosis.text = p.diagnosis;
        _instructions.text = p.instructions;
        _current = [for (final m in store.prescriptionMedications(p)) m.copy()];
      }
    }
  }

  @override
  void dispose() {
    _diagnosis.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Medication _blankMedication() => Medication(
    id: newId(),
    name: '',
    strength: '',
    unitsPerDose: 1,
    stock: 30,
    threshold: 10,
    capacity: 30,
    createdAt: DateTime.now(),
    schedules: [
      DoseSchedule(id: newId(), minutes: 480, weekdays: {1, 2, 3, 4, 5, 6, 7}),
    ],
  );

  Future<Medication?> _openEditor(Medication draft, {required bool existing}) => Navigator.push<Medication>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => existing
          ? MedicationEditor(isNew: true, draft: draft, appBarAction: 'Listo', bottomAction: 'Aplicar cambios')
          : MedicationEditor(isNew: true, draft: draft),
    ),
  );

  Future<void> _editNew([int? index]) async {
    final med = await _openEditor(index == null ? _blankMedication() : _new[index].copy(), existing: false);
    if (med == null || !mounted) return;
    setState(() => index == null ? _new.add(med) : _new[index] = med);
  }

  Future<void> _editCurrent(int index) async {
    final med = await _openEditor(_current[index].copy(), existing: true);
    if (med == null || !mounted) return;
    setState(() => _current[index] = med);
  }

  /// Revisión sencilla por nombre: avisa si un medicamento menciona una alergia registrada.
  List<String> _allergyWarnings(Patient patient) => [
    for (final m in [..._new, ..._current.where((m) => !_remove.contains(m.id))])
      for (final a in patient.allergies)
        if (a.trim().isNotEmpty && m.name.toLowerCase().contains(a.trim().toLowerCase())) '${m.name} (alergia a $a)',
  ];

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final warnings = _allergyWarnings(store.data.patient);
    if (warnings.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Posible alergia'),
          content: Text('El paciente tiene registrada una alergia relacionada con:\n${warnings.join('\n')}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Revisar')),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                _editing ? 'Guardar de todos modos' : 'Emitir de todos modos',
                style: const TextStyle(color: AppTheme.alert),
              ),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final error = _editing
        ? store.updatePrescription(
            widget.prescriptionId!,
            diagnosis: _diagnosis.text,
            instructions: _instructions.text,
            edited: _current,
            added: _new,
            removeIds: _remove,
          )
        : store.addPrescription(
            diagnosis: _diagnosis.text,
            instructions: _instructions.text,
            newMedications: _new,
            suspendIds: _suspend,
          );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(_editing ? 'Receta modificada.' : 'Receta emitida.')));
  }

  Widget _medCard(
    Medication m, {
    required VoidCallback onTap,
    required Widget trailing,
    String? tag,
    bool off = false,
  }) {
    final soft = TextStyle(fontSize: 13, color: AppTheme.textSoft);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        kind: off ? CardKind.warning : CardKind.plain,
        onTap: off ? null : onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(m.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      if (tag != null) ...[const SizedBox(width: 6), Pill(tag, kind: PillKind.ok)],
                    ],
                  ),
                  if (off)
                    const Text('Se suspenderá al guardar', style: TextStyle(fontWeight: FontWeight.w600))
                  else ...[
                    Text('${m.doseText} · ${m.scheduleText}'),
                    Text(m.durationText, style: soft),
                    if (m.instructionsText.isNotEmpty) Text('Indicaciones: ${m.instructionsText}', style: soft),
                  ],
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final patient = store.data.patient;
    final active = store.activeMedications;
    final keeps = _editing
        ? _current.where((m) => !_remove.contains(m.id)).length
        : active.where((m) => !_suspend.contains(m.id)).length;
    final canSave = _diagnosis.text.trim().isNotEmpty && (_new.isNotEmpty || keeps > 0);
    final action = _editing ? 'Guardar' : 'Emitir';

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Modificar receta' : 'Nueva receta'),
        actions: [
          TextButton(
            onPressed: canSave ? _save : null,
            child: Text(
              action,
              style: TextStyle(color: canSave ? Colors.white : Colors.white54, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PatientHeader(patient: patient),
          const SizedBox(height: 8),
          AllergiesCard(patient: patient),
          const SizedBox(height: 14),
          TextField(
            controller: _diagnosis,
            maxLines: null,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Diagnóstico'),
          ),
          const SizedBox(height: 18),
          if (_editing) ...[
            const SectionTitle('Medicamentos de la receta'),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'Toca uno para cambiar dosis, horario, indicaciones o duración. Los cuidadores verán el cambio al guardar.',
                style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
              ),
            ),
            for (var i = 0; i < _current.length; i++)
              _medCard(
                _current[i],
                off: _remove.contains(_current[i].id),
                onTap: () => _editCurrent(i),
                trailing: _remove.contains(_current[i].id)
                    ? IconButton(
                        tooltip: 'Conservar en la receta',
                        icon: const Icon(Icons.undo),
                        onPressed: () => setState(() => _remove.remove(_current[i].id)),
                      )
                    : IconButton(
                        tooltip: 'Quitar de la receta',
                        icon: const Icon(Icons.delete_outline, color: AppTheme.alert),
                        onPressed: () => setState(() => _remove.add(_current[i].id)),
                      ),
              ),
            if (_new.isNotEmpty) const SectionTitle('Medicamentos que se agregan'),
          ] else
            const SectionTitle('Medicamentos nuevos'),
          for (var i = 0; i < _new.length; i++)
            _medCard(
              _new[i],
              tag: _editing ? 'Nuevo' : null,
              onTap: () => _editNew(i),
              trailing: IconButton(
                tooltip: 'Quitar de la receta',
                icon: const Icon(Icons.delete_outline, color: AppTheme.alert),
                onPressed: () => setState(() => _new.removeAt(i)),
              ),
            ),
          AppButton('+ Agregar medicamento', kind: BtnKind.secondary, onPressed: () => _editNew()),
          if (!_editing && active.isNotEmpty) ...[
            const SizedBox(height: 18),
            const SectionTitle('Tratamiento actual'),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'Desactiva los medicamentos que se suspenden con esta receta.',
                style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
              ),
            ),
            CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  for (final m in active)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(m.fullName),
                      subtitle: Text(_suspend.contains(m.id) ? 'Se suspenderá' : 'Continúa · ${m.scheduleText}'),
                      value: !_suspend.contains(m.id),
                      onChanged: (on) => setState(() => on ? _suspend.remove(m.id) : _suspend.add(m.id)),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          TextField(
            controller: _instructions,
            minLines: 2,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Indicaciones generales (opcional)',
              hintText: 'Dieta, cuidados, próxima cita...',
              alignLabelWithHint: true,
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
          AppButton(_editing ? 'Guardar cambios' : 'Emitir receta', onPressed: canSave ? _save : null),
        ],
      ),
    );
  }
}

// ---------- Detalle de la receta ----------

class PrescriptionDetailScreen extends StatefulWidget {
  const PrescriptionDetailScreen({super.key, required this.prescriptionId});
  final String prescriptionId;

  @override
  State<PrescriptionDetailScreen> createState() => _PrescriptionDetailScreenState();
}

class _PrescriptionDetailScreenState extends State<PrescriptionDetailScreen> {
  bool _sharing = false;

  Future<void> _share(Prescription p, Patient patient) async {
    setState(() => _sharing = true);
    try {
      final file = await _prescriptionPdf(p, patient);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Receta médica'));
    } catch (_) {
      if (mounted) showSnack(context, 'No se pudo generar la receta en PDF.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final p = store.prescriptionById(widget.prescriptionId);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Receta')),
        body: const EmptyHint('La receta no existe.'),
      );
    }
    final patient = store.data.patient;
    final doctorLine = [
      if (p.doctorLicense.isNotEmpty) 'Cédula profesional ${p.doctorLicense}',
      if (p.doctorSpecialty.isNotEmpty) p.doctorSpecialty,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(title: const Text('Receta médica')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.doctorName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                if (doctorLine.isNotEmpty) Text(doctorLine, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                const SizedBox(height: 4),
                Text('Emitida: ${fmtDateTime(p.createdAt)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (p.wasModified) ...[
                  const SizedBox(height: 4),
                  Pill('Modificada: ${fmtDateTime(p.updatedAt!)} · ${p.updatedBy}', kind: PillKind.warn),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _InfoBlock('Paciente', '${patient.fullName}\n${patient.summary}'),
          _InfoBlock('Diagnóstico', p.diagnosis),
          const SectionTitle('Medicamentos'),
          for (final item in p.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                        if (!item.isNew) const Pill('Continúa'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${item.dose} · ${item.schedule}'),
                    Text(item.duration, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
                    if (item.instructions.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Indicaciones: ${item.instructions}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ],
                ),
              ),
            ),
          if (p.suspended.isNotEmpty) ...[
            CardBox(kind: CardKind.warning, child: Text('Se suspendieron: ${p.suspended.join(', ')}')),
            const SizedBox(height: 12),
          ],
          if (p.instructions.isNotEmpty) _InfoBlock('Indicaciones generales', p.instructions),
          if (store.canEditPrescription(p)) ...[
            AppButton(
              'Modificar receta',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(fullscreenDialog: true, builder: (_) => PrescriptionEditor(prescriptionId: p.id)),
              ),
            ),
            const SizedBox(height: 8),
          ],
          AppButton(
            _sharing ? 'Preparando PDF...' : 'Compartir receta (PDF)',
            kind: BtnKind.secondary,
            onPressed: _sharing ? null : () => _share(p, patient),
          ),
        ],
      ),
    );
  }
}

Future<File> _prescriptionPdf(Prescription p, Patient patient) async {
  final bytes = await buildPrescriptionPdf(p, patient);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/Receta-${patient.nickname.replaceAll(' ', '_')}-${p.id.substring(0, 8)}.pdf');
  await file.writeAsBytes(bytes);
  return file;
}

/// Receta en PDF (tamaño carta) lista para imprimir y firmar.
Future<Uint8List> buildPrescriptionPdf(Prescription p, Patient patient) {
  final doc = pw.Document();
  // Todo el texto pasa por pdfSafe: lo escrito con el teclado del iPhone puede traer comillas tipográficas.
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final doctorLine = [
    if (p.doctorLicense.isNotEmpty) 'Cédula profesional ${p.doctorLicense}',
    if (p.doctorSpecialty.isNotEmpty) p.doctorSpecialty,
  ].join(' · ');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => [
        _pdfText('Receta médica', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        _pdfText(p.doctorName, style: bold.copyWith(fontSize: 13)),
        if (doctorLine.isNotEmpty) _pdfText(doctorLine),
        _pdfText('Fecha: ${fmtDateTime(p.createdAt)}'),
        if (p.wasModified) _pdfText('Modificada: ${fmtDateTime(p.updatedAt!)} por ${p.updatedBy}'),
        pw.Divider(),
        _pdfText('Paciente: ${patient.fullName}', style: bold),
        _pdfText(patient.summary),
        if (patient.recordNumber.isNotEmpty) _pdfText('Expediente: ${patient.recordNumber}'),
        _pdfText('Alergias: ${patient.allergies.isEmpty ? 'Ninguna registrada' : patient.allergies.join(', ')}'),
        pw.SizedBox(height: 12),
        _pdfText('Diagnóstico', style: bold),
        _pdfText(p.diagnosis),
        pw.SizedBox(height: 12),
        _pdfText('Tratamiento', style: bold),
        for (var i = 0; i < p.items.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _pdfText('${i + 1}. ${p.items[i].name}', style: bold),
                _pdfText('${p.items[i].dose} · ${p.items[i].schedule}'),
                _pdfText(p.items[i].duration),
                if (p.items[i].instructions.isNotEmpty) _pdfText('Indicaciones: ${p.items[i].instructions}'),
              ],
            ),
          ),
        if (p.suspended.isNotEmpty) ...[pw.SizedBox(height: 10), _pdfText('Se suspenden: ${p.suspended.join(', ')}')],
        if (p.instructions.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          _pdfText('Indicaciones generales', style: bold),
          _pdfText(p.instructions),
        ],
        pw.SizedBox(height: 48),
        pw.Container(
          width: 220,
          padding: const pw.EdgeInsets.only(top: 4),
          decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.8))),
          child: _pdfText('Firma del médico'),
        ),
      ],
    ),
  );
  return doc.save();
}

// ---------- Recetas en modo lectura (cuidadores) ----------

class PrescriptionsListScreen extends StatelessWidget {
  const PrescriptionsListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prescriptions = context.watch<AppStore>().data.prescriptions;
    return Scaffold(
      appBar: AppBar(title: const Text('Recetas del médico')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (prescriptions.isEmpty) const EmptyHint('El médico aún no ha emitido recetas.'),
          for (final p in prescriptions)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: PrescriptionCard(p)),
        ],
      ),
    );
  }
}

pw.Widget _pdfText(String text, {pw.TextStyle? style}) => pw.Text(pdfSafe(text), style: style);

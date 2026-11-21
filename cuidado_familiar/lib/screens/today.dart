import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services.dart';
import '../store.dart';
import '../theme.dart';
import 'doctor.dart' show PrescriptionDetailScreen;
import 'refills.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  DateTime _now = DateTime.now();
  Timer? _tick;
  int _weekOffset = 0; // 0 = esta semana, -1 = la anterior, 1 = la siguiente
  final _scroll = ScrollController();
  final _todayKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() => _now = DateTime.now()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Lleva la vista al día de hoy (o al inicio si es otra semana).
  void _focus() {
    if (!mounted) return;
    final ctx = _todayKey.currentContext;
    if (_weekOffset == 0 && ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        alignment: 0.02,
      );
    } else if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _goToWeek(int offset) {
    setState(() => _weekOffset = offset);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus());
  }

  DateTime get _weekStart {
    final today = DateTime(_now.year, _now.month, _now.day);
    return DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1) + _weekOffset * 7,
    );
  }

  void _openFlow(DoseSlot slot) {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AdministrationFlow(slot: slot),
      ),
    );
  }

  /// Aviso de los últimos 2 días cuando el médico emite o modifica la receta.
  /// Va fijo arriba (como el selector de semana) para que se vea aunque la lista
  /// salte al día de hoy.
  Widget? _prescriptionNotice(BuildContext context, AppStore store) {
    if (store.data.prescriptions.isEmpty) return null;
    final p = store.data.prescriptions.first;
    if (DateTime.now().difference(p.lastChange) > const Duration(days: 2)) {
      return null;
    }
    final who = p.wasModified ? p.updatedBy : p.doctorName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: CardBox(
        kind: CardKind.highlighted,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PrescriptionDetailScreen(prescriptionId: p.id),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_outlined, color: AppTheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.wasModified ? 'Receta modificada' : 'Nueva receta',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$who · ${fmtDateTime(p.lastChange)}',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                  ),
                  const Text(
                    'Revisa los cambios en dosis, horarios e indicaciones.',
                    style: TextStyle(fontSize: 13),
                  ),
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
    final today = DateTime(_now.year, _now.month, _now.day);
    final start = _weekStart;
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(start.year, start.month, start.day + i),
    ];
    final onShift = store.caregiverOnShift;

    return Scaffold(
      appBar: AppBar(title: Text('${store.data.patient.nickname} · Semana')),
      body: Column(
        children: [
          // El selector de semana queda fijo arriba, aunque la lista se desplace.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: _weekHeader(days.first, days.last),
          ),
          ?_prescriptionNotice(context, store),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardBox(
                    child: onShift == null
                        ? const Text('Nadie está en turno ahora')
                        : Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(text: 'En turno: '),
                                TextSpan(
                                  text: firstName(onShift.name),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (onShift.shiftText != null)
                                  TextSpan(text: ' · ${onShift.shiftText}'),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  for (final med in store.lowStockMedications)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: CardBox(
                        kind: CardKind.warning,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RefillsScreen(),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reposición: ${med.name}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Quedan ${med.stock} tabletas (umbral ${med.threshold})',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSoft,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              store.openRefillFor(med.id) == null
                                  ? 'Toca para solicitar la reposición'
                                  : '${refillStatusLabel(store.openRefillFor(med.id)!.status)} · toca para ver',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (final day in days)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _daySection(store, day, today),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _weekHeader(DateTime first, DateTime last) {
    return CardBox(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Semana anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _goToWeek(_weekOffset - 1),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Semana del ${fmtDayMonth(first)} al ${fmtDayMonthYear(last)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (_weekOffset != 0)
                  TextButton(
                    onPressed: () => _goToWeek(0),
                    child: const Text('Volver a esta semana'),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Semana siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _goToWeek(_weekOffset + 1),
          ),
        ],
      ),
    );
  }

  /// Tarjeta de un día: encabezado de color con la fecha exacta y sus dosis.
  Widget _daySection(AppStore store, DateTime day, DateTime today) {
    final slots = store.slotsOn(day);
    final palette = DayPalette.forWeekday(day.weekday);
    final isToday = day == today;
    final isPast = day.isBefore(today);

    DoseSlot?
    next; // la primera dosis de hoy por atender lleva el botón de registrar
    if (isToday) {
      for (final s in slots) {
        final st = store.statusOf(s);
        if (st == DoseStatus.pending || st == DoseStatus.late) {
          next = s;
          break;
        }
      }
    }

    return Container(
      key: isToday ? _todayKey : null,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.tint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isToday ? palette.accent : palette.band,
          width: isToday ? 2.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: palette.band,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fmtLongDay(day),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: palette.accent,
                        ),
                      ),
                      Text(
                        '${day.year} · ${slots.isEmpty ? 'sin dosis' : '${slots.length} dosis'}',
                        style: TextStyle(fontSize: 12, color: palette.accent),
                      ),
                    ],
                  ),
                ),
                if (isToday) const Pill('Hoy', kind: PillKind.on),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: slots.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'Sin dosis programadas',
                      style: TextStyle(color: AppTheme.textSoft),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < slots.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: palette.band),
                        slots[i].id == next?.id
                            ? _nextCard(store, slots[i])
                            : _row(store, slots[i], isPast),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _relativeChip(AppStore store, DoseSlot slot) {
    final diff = slot.date.difference(_now).inMinutes;
    if (store.statusOf(slot) == DoseStatus.late) {
      return const Pill('Atrasada', kind: PillKind.bad);
    }
    if (diff <= 0) return const Pill('Ahora', kind: PillKind.warn);
    if (diff < 60) return Pill('En $diff min', kind: PillKind.warn);
    return Pill('A las ${fmtHm(slot.date)}');
  }

  Widget _nextCard(AppStore store, DoseSlot slot) {
    final late = store.statusOf(slot) == DoseStatus.late;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: CardBox(
        kind: late ? CardKind.warning : CardKind.highlighted,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${fmtHm(slot.date)} · ${slot.med.name}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _relativeChip(store, slot),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${slot.med.unitsPerDose} ${plural(slot.med.unitsPerDose, 'tableta', 'tabletas')} · ${slot.med.strength}',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
            InstructionsBox(slot.med),
            const SizedBox(height: 10),
            AppButton(
              'Verificar y registrar',
              onPressed: () => _openFlow(slot),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(AppStore store, DoseSlot slot, bool isPast) {
    final status = store.statusOf(slot);
    final log = store.logFor(slot);
    final chip = switch (status) {
      DoseStatus.administered => Pill(
        '${firstName(log?.caregiverName ?? '')} · ${log == null ? '' : fmtHm(log.recordedAt)}',
        kind: PillKind.ok,
      ),
      DoseStatus.omitted => const Pill('Omitida', kind: PillKind.bad),
      DoseStatus.late => Pill(
        isPast ? 'Sin registro' : 'Atrasada',
        kind: PillKind.bad,
      ),
      DoseStatus.pending => const Pill('Pendiente'),
    };
    // Solo se registran dosis de hoy o de días anteriores, nunca de días futuros.
    final endOfToday = DateTime(_now.year, _now.month, _now.day + 1);
    final open =
        (status == DoseStatus.pending || status == DoseStatus.late) &&
        slot.date.isBefore(endOfToday);
    return InkWell(
      onTap: open ? () => _openFlow(slot) : null,
      onLongPress: open ? () => _markOmitted(store, slot) : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${fmtHm(slot.date)} · ${slot.med.name}'),
                  if (slot.med.conditions.isNotEmpty)
                    Text(
                      slot.med.conditions.join(' · '),
                      style: TextStyle(fontSize: 12, color: AppTheme.textSoft),
                    ),
                ],
              ),
            ),
            chip,
          ],
        ),
      ),
    );
  }

  Future<void> _markOmitted(AppStore store, DoseSlot slot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Marcar como omitida?'),
        content: Text(
          '${slot.med.fullName} de las ${fmtHm(slot.date)} quedará registrada como omitida.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'Marcar omitida',
              style: TextStyle(color: AppTheme.alert),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      store.register(slot, duplicate: false, status: DoseLogStatus.omitted);
    }
  }
}

// ---------- Flujo de administración en tres pasos ----------

class AdministrationFlow extends StatefulWidget {
  const AdministrationFlow({super.key, required this.slot});
  final DoseSlot slot;

  @override
  State<AdministrationFlow> createState() => _AdministrationFlowState();
}

class _AdministrationFlowState extends State<AdministrationFlow> {
  final _recorder = VoiceRecorder();
  int _step = 1;
  XFile? _photo;
  bool _confirmed = false;
  String? _noteId;
  Duration? _noteDuration;
  DoseLog? _registered;

  DoseSlot get slot => widget.slot;

  @override
  void initState() {
    super.initState();
    _recorder.addListener(() {
      if (_recorder.micDenied && mounted) {
        _recorder.micDenied = false;
        showSnack(
          context,
          'Permite el micrófono en los ajustes del teléfono para grabar notas de voz.',
        );
      }
    });
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (photo != null && mounted) {
        setState(() {
          _photo = photo;
          _step = 2;
        });
      }
    } catch (_) {
      if (mounted) {
        showSnack(
          context,
          'La cámara no está disponible. Puedes continuar sin foto.',
        );
      }
    }
  }

  void _retake() => setState(() {
    _photo = null;
    _confirmed = false;
    _step = 1;
  });

  Future<void> _toggleRecording(AppStore store) async {
    if (_recorder.isRecording) {
      final clip = await _recorder.stop();
      if (clip != null) {
        final note = store.addNote(clip.fileName, clip.duration);
        setState(() {
          _noteId = note.id;
          _noteDuration = clip.duration;
        });
      }
    } else {
      await _recorder.start(store.voiceDir);
    }
  }

  Future<void> _attemptRegister(AppStore store) async {
    if (_recorder.isRecording) await _toggleRecording(store);
    final dup = store.duplicateWarning(slot);
    if (dup == null) {
      _finish(store, false);
      return;
    }
    if (!mounted) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(
          '⚠ Posible duplicidad',
          style: TextStyle(color: AppTheme.alert),
        ),
        content: Text(
          '${slot.med.name} ya se registró hoy a las ${fmtHm(dup.recordedAt)} por ${dup.caregiverName}. ¿Es una dosis adicional?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'Registrar de todos modos',
              style: TextStyle(color: AppTheme.alert),
            ),
          ),
        ],
      ),
    );
    if (proceed == true) _finish(store, true);
  }

  void _finish(AppStore store, bool duplicate) {
    final log = store.register(slot, duplicate: duplicate, noteId: _noteId);
    if (mounted) {
      setState(() {
        _registered = log;
        _step = 3;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final title = _step == 3
        ? 'Listo'
        : (_step == 1 ? 'Verificar medicamento' : 'Confirmar administración');
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: false,
        leading: _step == 3
            ? null
            : IconButton(
                tooltip: _step == 2 ? 'Volver al paso anterior' : 'Cerrar',
                icon: Icon(_step == 2 ? Icons.arrow_back : Icons.close),
                onPressed: _step == 2 ? _retake : () => Navigator.pop(context),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          StepsBar(_step),
          const SizedBox(height: 12),
          if (_step == 1) ..._captureStep(store),
          if (_step == 2) ..._confirmStep(store),
          if (_step == 3) ..._doneStep(store),
        ],
      ),
    );
  }

  String get _units =>
      '${slot.med.unitsPerDose} ${plural(slot.med.unitsPerDose, 'tableta', 'tabletas')}';

  List<Widget> _captureStep(AppStore store) => [
    Container(
      height: 280,
      decoration: BoxDecoration(
        color: const Color(0xFF0C1418),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 60, vertical: 50),
            decoration: BoxDecoration(
              border: Border.all(color: AppTheme.accent, width: 2),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const Icon(
            Icons.photo_camera_outlined,
            color: Colors.white54,
            size: 48,
          ),
          const Positioned(
            bottom: 10,
            child: Text(
              'Centra la pastilla dentro del marco',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    CardBox(
      kind: CardKind.highlighted,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Esperado: ${slot.med.fullName}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          Text(
            '$_units · ${store.data.patient.nickname} · ${fmtHm(slot.date)}',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
        ],
      ),
    ),
    InstructionsBox(slot.med),
    if (store.data.patient.allergies.isNotEmpty) ...[
      const SizedBox(height: 8),
      Text(
        'Alergias: ${store.data.patient.allergies.join(', ')}',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppTheme.alert,
        ),
      ),
    ],
    const SizedBox(height: 12),
    AppButton('Abrir cámara y capturar', onPressed: _capture),
    const SizedBox(height: 8),
    AppButton(
      'Continuar sin foto',
      kind: BtnKind.secondary,
      onPressed: () => setState(() => _step = 2),
    ),
    const SizedBox(height: 8),
    Center(
      child: Text(
        'Buena luz y enfoque mejoran la verificación.',
        style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
      ),
    ),
  ];

  List<Widget> _confirmStep(AppStore store) => [
    if (_photo != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            File(_photo!.path),
            height: 140,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      ),
    if (!_confirmed) ...[
      CardBox(
        kind: CardKind.highlighted,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '¿La pastilla coincide con la dosis programada?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              '${slot.med.fullName} · $_units',
              style: TextStyle(color: AppTheme.textSoft),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppButton(
        'Sí, coincide',
        onPressed: () => setState(() => _confirmed = true),
      ),
      const SizedBox(height: 8),
      AppButton(
        'No coincide, repetir captura',
        kind: BtnKind.secondary,
        onPressed: _retake,
      ),
    ] else ...[
      CardBox(
        kind: CardKind.success,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '✓ Coincide con la dosis programada',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.success,
              ),
            ),
            Text(
              '${slot.med.fullName} · $_units',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
          ],
        ),
      ),
      InstructionsBox(slot.med, title: 'Recuerda las indicaciones'),
      const SizedBox(height: 8),
      _infoRow('Fecha y hora', Pill(fmtDateTime(DateTime.now()))),
      _infoRow('Dosis', Pill(_units)),
      _infoRow('Cuidador', Pill(store.currentCaregiver?.name ?? '-')),
      ListenableBuilder(
        listenable: _recorder,
        builder: (context, _) => _infoRow(
          'Nota de voz (opcional)',
          GestureDetector(
            onTap: () => _toggleRecording(store),
            child: _recorder.isRecording
                ? Pill(
                    '■ Detener · ${fmtDuration(_recorder.elapsed)}',
                    kind: PillKind.bad,
                  )
                : _noteDuration != null
                ? Pill(
                    '✓ Guardada · ${fmtDuration(_noteDuration!)}',
                    kind: PillKind.ok,
                  )
                : const Pill('● Grabar', kind: PillKind.on),
          ),
        ),
      ),
      const SizedBox(height: 12),
      AppButton(
        'Registrar administración',
        onPressed: () => _attemptRegister(store),
      ),
    ],
  ];

  Widget _infoRow(String label, Widget chip) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        chip,
      ],
    ),
  );

  List<Widget> _doneStep(AppStore store) {
    final meds = store.data.medications.where((m) => m.id == slot.med.id);
    final med = meds.isEmpty ? null : meds.first;
    return [
      const SizedBox(height: 16),
      Center(
        child: Container(
          width: 84,
          height: 84,
          decoration: const BoxDecoration(
            color: AppTheme.success,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check, color: Colors.white, size: 52),
        ),
      ),
      const SizedBox(height: 12),
      const Center(
        child: Text(
          'Administración registrada',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ),
      const SizedBox(height: 6),
      Center(
        child: Text(
          '${slot.med.fullName} · ${firstName(_registered?.caregiverName ?? '')}\n${_registered == null ? '' : fmtDateTime(_registered!.recordedAt)}',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSoft),
        ),
      ),
      const SizedBox(height: 10),
      Center(
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            if (_registered?.possibleDuplicate == true)
              const Pill('Marcada como posible duplicado', kind: PillKind.warn),
            const Pill('Guardado en este dispositivo', kind: PillKind.ok),
          ],
        ),
      ),
      if (med != null && med.isLow) ...[
        const SizedBox(height: 12),
        CardBox(
          kind: CardKind.warning,
          child: Text(
            'Quedan ${med.stock} tabletas de ${med.name}. Considera pedir reposición.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
      const SizedBox(height: 24),
      AppButton('Volver al inicio', onPressed: () => Navigator.pop(context)),
    ];
  }
}

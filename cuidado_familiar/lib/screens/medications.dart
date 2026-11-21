import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'refills.dart';

/// Vista de los cuidadores: inventario y reposiciones de lo que recetó el médico.
/// Los medicamentos solo los da de alta el médico, con una receta.
class MedicationsScreen extends StatelessWidget {
  const MedicationsScreen({super.key});

  void _openRefills(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RefillsScreen()));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final open = store.openRefills;
    final pending = store.pendingRefillCount;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicinas · Inventario'),
        actions: [
          IconButton(
            tooltip: 'Reposiciones',
            icon: Badge(
              isLabelVisible: pending > 0,
              label: Text('$pending'),
              child: const Icon(Icons.shopping_cart_outlined),
            ),
            onPressed: () => _openRefills(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          PhotoBanner(
            image: AppImages.pills,
            height: 140,
            alignment: const Alignment(0, -0.3),
            title: plural(
              store.activeMedications.length,
              '1 medicamento activo',
              '${store.activeMedications.length} medicamentos activos',
            ),
            subtitle: store.lowStockMedications.isEmpty
                ? 'Inventario al día'
                : '${store.lowStockMedications.length} con existencia baja',
          ),
          const SizedBox(height: 14),
          if (open.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CardBox(
                kind: CardKind.warning,
                onTap: () => _openRefills(context),
                child: Row(
                  children: [
                    const Icon(Icons.shopping_cart_outlined, color: AppTheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reposiciones en curso (${open.length})',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            pending > 0
                                ? store.isCaregiverAdmin
                                      ? '$pending ${plural(pending, 'espera', 'esperan')} que la autorices y la pagues'
                                      : '$pending ${plural(pending, 'espera', 'esperan')} autorización del cuidador administrador'
                                : 'Toca para ver su estado',
                            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: AppTheme.textSoft),
                  ],
                ),
              ),
            ),
          if (store.activeMedications.isEmpty) const EmptyHint('El médico aún no ha recetado medicamentos.'),
          for (final med in store.activeMedications)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MedicationCard(med: med),
            ),
          CardBox(
            onTap: () => showDialog<void>(context: context, builder: (_) => const PharmacyDialog()),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Farmacia: ${store.data.pharmacy.name}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Pedidos por correo · ${store.data.pharmacy.email}',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
                Text(
                  store.data.pharmacy.hasPayPal
                      ? 'Pago solo con PayPal · paypal.me/${store.data.pharmacy.paypalHandle}'
                      : 'Pago solo con PayPal · falta configurar la cuenta de la farmacia',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: store.data.pharmacy.hasPayPal ? AppTheme.textSoft : AppTheme.alert,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicationCard extends StatelessWidget {
  const _MedicationCard({required this.med});
  final Medication med;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final refill = store.openRefillFor(med.id);
    return CardBox(
      kind: med.isLow ? CardKind.warning : CardKind.plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(med.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              Pill(med.isLow ? 'Bajo' : 'Bien', kind: med.isLow ? PillKind.warn : PillKind.ok),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${med.stock} de ${med.capacity} tabletas (umbral ${med.threshold})',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 8),
          AppProgressBar(med.stockProgress, low: med.isLow),
          const SizedBox(height: 8),
          Text('${med.doseText} · ${med.scheduleText}', style: const TextStyle(fontSize: 14)),
          if (med.endsAt != null || med.prescribedBy.isNotEmpty)
            Text(
              [
                if (med.endsAt != null) med.durationText,
                if (med.prescribedBy.isNotEmpty) 'Recetado por ${med.prescribedBy}',
              ].join(' · '),
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
          InstructionsBox(med, title: 'Indicaciones del médico'),
          if (refill != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.shopping_cart_outlined, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    refillStatusLabel(refill.status),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppButton(
              'Ver reposición',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RefillsScreen())),
            ),
          ] else if (med.isLow) ...[
            const SizedBox(height: 10),
            AppButton(
              'Solicitar reposición',
              onPressed: () {
                store.requestRefill(med);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RefillsScreen()));
              },
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  'Agregar tabletas',
                  kind: BtnKind.secondary,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _AddStockDialog(med: med),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  'Receta e inventario',
                  kind: BtnKind.secondary,
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => MedicationEditor(isNew: false, draft: med.copy())),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddStockDialog extends StatefulWidget {
  const _AddStockDialog({required this.med});
  final Medication med;

  @override
  State<_AddStockDialog> createState() => _AddStockDialogState();
}

class _AddStockDialogState extends State<_AddStockDialog> {
  int _amount = 30;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar tabletas'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.med.fullName} · existencia actual: ${widget.med.stock}'),
          const SizedBox(height: 4),
          Text(
            'Úsalo para entradas que no vienen de una reposición solicitada.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 12),
          StepperRow(
            label: 'Tabletas',
            value: _amount,
            min: 1,
            max: 500,
            step: 5,
            onChanged: (v) => setState(() => _amount = v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        TextButton(
          onPressed: () {
            context.read<AppStore>().restock(widget.med.id, _amount);
            Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// Datos de la farmacia. Los administra el cuidador administrador (la familia paga las reposiciones);
/// a la cuenta de PayPal se envían los pagos.
class PharmacyDialog extends StatefulWidget {
  const PharmacyDialog({super.key});

  @override
  State<PharmacyDialog> createState() => _PharmacyDialogState();
}

class _PharmacyDialogState extends State<PharmacyDialog> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _paypal;
  late String _currency;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppStore>().data.pharmacy;
    _name = TextEditingController(text: p.name);
    _email = TextEditingController(text: p.email);
    _paypal = TextEditingController(text: p.paypalHandle);
    _currency = p.currency;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _paypal.dispose();
    super.dispose();
  }

  void _save() {
    final handle = parsePayPalHandle(_paypal.text);
    if (_name.text.trim().isEmpty || !_email.text.contains('@')) {
      setState(() => _error = 'Escribe el nombre y un correo válido.');
      return;
    }
    if (handle == null) {
      setState(() => _error = 'El usuario de PayPal.me no es válido. Usa solo letras y números.');
      return;
    }
    context.read<AppStore>().mutate((d) {
      d.pharmacy = Pharmacy(
        name: _name.text.trim(),
        email: _email.text.trim(),
        paypalHandle: handle,
        currency: _currency,
      );
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.read<AppStore>().isCaregiverAdmin; // solo el cuidador administrador la edita
    return AlertDialog(
      title: const Text('Farmacia y pago'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isAdmin) ...[
              Text(
                'Solo el cuidador administrador puede cambiar estos datos.',
                style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _name,
              enabled: isAdmin,
              decoration: const InputDecoration(labelText: 'Nombre de la farmacia'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              enabled: isAdmin,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Correo para los pedidos'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _paypal,
              enabled: isAdmin,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Usuario de PayPal.me de la farmacia',
                hintText: 'paypal.me/usuario',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Los pagos de reposición se envían a esta cuenta. Verifica que sea la correcta.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSoft),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'MXN', label: Text('MXN')),
                ButtonSegment(value: 'USD', label: Text('USD')),
              ],
              selected: {_currency},
              onSelectionChanged: isAdmin ? (s) => setState(() => _currency = s.first) : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(isAdmin ? 'Cancelar' : 'Cerrar')),
        if (isAdmin) TextButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

// ---------- Editor de medicamento ----------

/// El médico edita dosis, indicaciones, horarios y duración. Con [isNew] es un medicamento para una
/// receta nueva: al agregarlo se devuelve con Navigator.pop y la receta lo guarda al emitirse.
/// Los cuidadores ven la receta en modo lectura y solo llevan el inventario.
class MedicationEditor extends StatefulWidget {
  const MedicationEditor({
    super.key,
    required this.isNew,
    required this.draft,
    this.appBarAction = 'Agregar',
    this.bottomAction = 'Agregar a la receta',
  });

  /// Modo borrador: los cambios no se guardan aquí; el medicamento se devuelve a la receta
  /// (nueva o en modificación) y se aplica al emitirla o al guardar los cambios.
  final bool isNew;
  final Medication draft;
  final String appBarAction;
  final String bottomAction;

  @override
  State<MedicationEditor> createState() => _MedicationEditorState();
}

class _MedicationEditorState extends State<MedicationEditor> {
  late final Medication _draft = widget.draft;
  late final bool _prescriber = context.read<AppStore>().isDoctor;
  late final _name = TextEditingController(text: _draft.name);
  late final _strength = TextEditingController(text: _draft.strength);
  late final _notes = TextEditingController(text: _draft.notes);
  late final _price = TextEditingController(text: _draft.unitPrice == 0 ? '' : _draft.unitPrice.toString());
  final _custom = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _strength.dispose();
    _notes.dispose();
    _price.dispose();
    _custom.dispose();
    super.dispose();
  }

  /// Cambios del médico: en un medicamento existente se guardan al momento.
  void _change(VoidCallback change) {
    setState(change);
    if (!widget.isNew) context.read<AppStore>().upsertMedication(_draft);
  }

  /// Cambios de inventario de los cuidadores.
  void _changeInventory(VoidCallback change) {
    setState(change);
    context.read<AppStore>().updateInventory(
      _draft.id,
      stock: _draft.stock,
      threshold: _draft.threshold,
      capacity: _draft.capacity,
      unitPrice: _draft.unitPrice,
    );
  }

  void _addCustomCondition() {
    final text = _custom.text.trim();
    if (text.isEmpty) return;
    if (!_draft.conditions.contains(text)) _change(() => _draft.conditions.add(text));
    _custom.clear();
  }

  Future<void> _suspend() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Suspender ${_draft.fullName}?'),
        content: const Text(
          'Dejará de aparecer en la semana de los cuidadores y no habrá más recordatorios. El historial de dosis se conserva.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Suspender', style: TextStyle(color: AppTheme.alert)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final error = context.read<AppStore>().suspendMedication(_draft.id);
    if (error != null) {
      showSnack(context, error);
    } else {
      Navigator.pop(context);
    }
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canAdd = _draft.name.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'Medicamento de la receta' : (_draft.name.isEmpty ? 'Medicamento' : _draft.name)),
        actions: [
          if (widget.isNew)
            TextButton(
              onPressed: canAdd ? () => Navigator.pop(context, _draft) : null,
              child: Text(
                widget.appBarAction,
                style: TextStyle(color: canAdd ? Colors.white : Colors.white54, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(14), children: _prescriber ? _doctorView(canAdd) : _caregiverView()),
    );
  }

  // ----- Vista del médico -----

  List<Widget> _doctorView(bool canAdd) {
    // En un medicamento que ya se está tomando no se puede fijar un fin anterior a hoy.
    final minDays = calendarDaysBetween(_draft.createdAt, DateTime.now()) + 1;
    final continuous = _draft.endsAt == null;
    return [
      _section('Medicamento', [
        TextField(
          controller: _name,
          onChanged: (v) => _change(() => _draft.name = v),
          decoration: const InputDecoration(labelText: 'Nombre'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _strength,
          onChanged: (v) => _change(() => _draft.strength = v),
          decoration: const InputDecoration(labelText: 'Concentración (por ejemplo, 50 mg)'),
        ),
        const SizedBox(height: 8),
        StepperRow(
          label: 'Tabletas por dosis',
          value: _draft.unitsPerDose,
          min: 1,
          max: 10,
          onChanged: (v) => _change(() => _draft.unitsPerDose = v),
        ),
      ]),
      _section('Indicaciones antes de administrar', [
        Text(
          'Los cuidadores las ven al consultar qué medicamento toca y al registrar la dosis.',
          style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final c in <String>{...conditionPresets, ..._draft.conditions})
              FilterChip(
                label: Text(c),
                selected: _draft.conditions.contains(c),
                onSelected: (on) => _change(() {
                  if (on) {
                    _draft.conditions.add(c);
                  } else {
                    _draft.conditions.remove(c);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _custom,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addCustomCondition(),
          decoration: InputDecoration(
            labelText: 'Otra indicación corta',
            suffixIcon: IconButton(
              tooltip: 'Agregar indicación',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _addCustomCondition,
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: null,
          onChanged: (v) => _change(() => _draft.notes = v),
          decoration: const InputDecoration(
            labelText: 'Notas (por ejemplo, 30 minutos antes de comer)',
            alignLabelWithHint: true,
          ),
        ),
      ]),
      _section('Duración del tratamiento', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tratamiento continuo'),
          value: continuous,
          onChanged: (on) => _change(() => _draft.setTreatmentDays(on ? 0 : (minDays > 7 ? minDays : 7))),
        ),
        if (!continuous) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final d in const [5, 7, 10, 14, 30, 90])
                if (d >= minDays)
                  ChoiceChip(
                    label: Text('$d días'),
                    selected: _draft.treatmentDays == d,
                    onSelected: (_) => _change(() => _draft.setTreatmentDays(d)),
                  ),
            ],
          ),
          StepperRow(
            label: 'Días',
            value: _draft.treatmentDays,
            min: minDays,
            max: 365,
            onChanged: (v) => _change(() => _draft.setTreatmentDays(v)),
          ),
        ],
        Text(_draft.durationText, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
      ]),
      _section('Horarios', [
        for (final s in _draft.schedules)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(fmtMinutes(s.minutes), style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(weekdaysSummary(s.weekdays)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_draft.schedules.length > 1)
                  IconButton(
                    tooltip: 'Quitar horario',
                    icon: const Icon(Icons.delete_outline, color: AppTheme.alert),
                    onPressed: () => _change(() => _draft.schedules.remove(s)),
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ScheduleEditor(schedule: s, onChanged: () => _change(() {})),
                ),
              );
            },
          ),
        const SizedBox(height: 4),
        AppButton(
          '+ Agregar otro horario',
          kind: BtnKind.secondary,
          onPressed: () => _change(
            () => _draft.schedules.add(DoseSchedule(id: newId(), minutes: 480, weekdays: {1, 2, 3, 4, 5, 6, 7})),
          ),
        ),
      ]),
      if (widget.isNew)
        AppButton(widget.bottomAction, onPressed: canAdd ? () => Navigator.pop(context, _draft) : null)
      else ...[
        CardBox(
          child: Text(
            'Existencia: ${_draft.stock} tabletas. El inventario y las reposiciones los llevan los cuidadores.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
          ),
        ),
        const SizedBox(height: 14),
        AppButton('Suspender tratamiento', kind: BtnKind.danger, onPressed: _suspend),
      ],
    ];
  }

  // ----- Vista de los cuidadores -----

  List<Widget> _caregiverView() {
    final currency = context.read<AppStore>().data.pharmacy.currency;
    return [
      _section('Receta del médico', [
        Text(_draft.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('${_draft.doseText} por toma'),
        Text(_draft.scheduleText),
        Text(_draft.durationText, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
        if (_draft.prescribedBy.isNotEmpty)
          Text('Recetado por ${_draft.prescribedBy}', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
      ]),
      InstructionsBox(_draft, title: 'Indicaciones del médico'),
      const SizedBox(height: 14),
      _section('Inventario y reposición', [
        StepperRow(
          label: 'Existencia',
          value: _draft.stock,
          onChanged: (v) => _changeInventory(() => _draft.stock = v),
        ),
        StepperRow(
          label: 'Umbral de reposición',
          value: _draft.threshold,
          max: 200,
          onChanged: (v) => _changeInventory(() => _draft.threshold = v),
        ),
        StepperRow(
          label: 'Capacidad (100 %)',
          value: _draft.capacity,
          min: 1,
          onChanged: (v) => _changeInventory(() => _draft.capacity = v),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => _changeInventory(() => _draft.unitPrice = double.tryParse(v.replaceAll(',', '.')) ?? 0),
          decoration: InputDecoration(
            labelText: 'Precio por tableta ($currency, opcional)',
            helperText: 'Sirve para calcular el monto de la reposición.',
          ),
        ),
      ]),
      Text(
        'Solo el médico puede cambiar la dosis, los horarios o las indicaciones.',
        style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
      ),
    ];
  }
}

class ScheduleEditor extends StatefulWidget {
  const ScheduleEditor({super.key, required this.schedule, required this.onChanged});
  final DoseSchedule schedule;
  final VoidCallback onChanged;

  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  DoseSchedule get s => widget.schedule;

  void _update(VoidCallback change) {
    setState(change);
    widget.onChanged();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: s.minutes ~/ 60, minute: s.minutes % 60),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null) _update(() => s.minutes = picked.hour * 60 + picked.minute);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Horario')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            onTap: _pickTime,
            child: Row(
              children: [
                const Expanded(child: Text('Hora')),
                Pill(fmtMinutes(s.minutes), kind: PillKind.on),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Días',
                  style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textSoft),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final day in weekdayOrder)
                      Builder(
                        builder: (context) {
                          final on = s.weekdays.contains(day.$2);
                          return Semantics(
                            label: day.$1,
                            selected: on,
                            button: true,
                            child: InkResponse(
                              onTap: () => _update(() {
                                if (on && s.weekdays.length > 1) {
                                  s.weekdays.remove(day.$2);
                                } else if (!on) {
                                  s.weekdays.add(day.$2);
                                }
                              }),
                              child: Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: on ? AppTheme.primary : const Color(0xFFE8EEF0),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  day.$1,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: on ? Colors.white : AppTheme.textSoft,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Recordar 15 min antes'),
                  value: s.remindBefore,
                  onChanged: (v) => _update(() => s.remindBefore = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Avisar a todos los cuidadores'),
                  value: s.notifyAll,
                  onChanged: (v) => _update(() => s.notifyAll = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppButton('Guardar horario', onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'medications.dart' show PharmacyDialog;

String refillStatusLabel(RefillStatus s) => switch (s) {
  RefillStatus.pending => 'Pendiente de autorización',
  RefillStatus.awaitingPayment => 'Autorizada · falta pagar con PayPal',
  RefillStatus.paid => 'Pagada · falta enviar el pedido',
  RefillStatus.ordered => 'Pedido enviado · esperando entrega',
  RefillStatus.received => 'Recibida',
  RefillStatus.rejected => 'Rechazada',
};

PillKind _statusKind(RefillStatus s) => switch (s) {
  RefillStatus.pending => PillKind.warn,
  RefillStatus.awaitingPayment => PillKind.warn,
  RefillStatus.paid => PillKind.ok,
  RefillStatus.ordered => PillKind.neutral,
  RefillStatus.received => PillKind.ok,
  RefillStatus.rejected => PillKind.bad,
};

Future<bool> _openLink(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(action, style: danger ? const TextStyle(color: AppTheme.alert) : null),
        ),
      ],
    ),
  );
  return ok == true;
}

class RefillsScreen extends StatelessWidget {
  const RefillsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final open = store.openRefills;
    final closed = store.closedRefills;

    return Scaffold(
      appBar: AppBar(title: const Text('Reposiciones')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lock_outline, size: 18, color: AppTheme.primary),
                    SizedBox(width: 6),
                    Text('Cómo funciona', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '1. Al llegar al umbral, la app crea la solicitud sola.\n'
                  '2. El cuidador administrador la autoriza.\n'
                  '3. El pago se hace únicamente con PayPal.\n'
                  '4. Se envía el pedido a la farmacia y se registra la entrega.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
          if (!store.data.pharmacy.hasPayPal) ...[
            const SizedBox(height: 12),
            CardBox(
              kind: CardKind.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Falta la cuenta de PayPal de la farmacia', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    store.isCaregiverAdmin
                        ? 'Sin ella no se puede autorizar ningún pago.'
                        : 'El cuidador administrador debe configurarla para poder autorizar pagos.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                  ),
                  if (store.isCaregiverAdmin) ...[
                    const SizedBox(height: 8),
                    AppButton(
                      'Configurar PayPal de la farmacia',
                      kind: BtnKind.secondary,
                      onPressed: () => showDialog<void>(context: context, builder: (_) => const PharmacyDialog()),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (open.isEmpty)
            const EmptyHint(
              'No hay reposiciones en curso. Se solicitarán solas cuando un medicamento llegue a su umbral.',
            ),
          for (final r in open) Padding(padding: const EdgeInsets.only(bottom: 12), child: _RefillCard(r)),
          if (closed.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                'Historial',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSoft),
              ),
            ),
            for (final r in closed.take(20)) Padding(padding: const EdgeInsets.only(bottom: 12), child: _RefillCard(r)),
          ],
        ],
      ),
    );
  }
}

class _RefillCard extends StatelessWidget {
  const _RefillCard(this.r);
  final RefillRequest r;

  Future<void> _pay(BuildContext context, AppStore store) async {
    final uri = store.paypalUri(r);
    if (uri == null) {
      showSnack(context, 'Configura primero la cuenta de PayPal de la farmacia.');
      return;
    }
    if (!await _openLink(uri) && context.mounted) {
      showSnack(context, 'No se pudo abrir PayPal. Abre este enlace en el navegador: $uri');
    }
  }

  Future<void> _paid(BuildContext context, AppStore store) async {
    final ok = await _confirm(
      context,
      title: '¿Ya hiciste el pago?',
      message:
          'La app no puede comprobar el pago en PayPal. Confirma solo si ya lo completaste: '
          '${fmtMoney(r.amount, r.currency)} a ${store.data.pharmacy.name}.',
      action: 'Sí, ya pagué',
    );
    if (!ok || !context.mounted) return;
    final error = store.markRefillPaid(r.id);
    if (error != null) showSnack(context, error);
  }

  Future<void> _reject(BuildContext context, AppStore store) async {
    final ok = await _confirm(
      context,
      title: '¿Rechazar la reposición?',
      message: 'No se pedirá ${r.medicationName}. La app no volverá a solicitarla en las próximas 24 horas.',
      action: 'Rechazar',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final error = store.rejectRefill(r.id);
    if (error != null) showSnack(context, error);
  }

  Future<void> _sendOrder(BuildContext context, AppStore store) async {
    if (await _openLink(store.orderUri(r))) {
      store.markRefillOrdered(r.id);
    } else if (context.mounted) {
      showSnack(context, 'No se pudo abrir el correo. Configura una app de correo en este teléfono.');
    }
  }

  Future<void> _receive(BuildContext context, AppStore store) async {
    var amount = r.quantity;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: const Text('Registrar entrega'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${r.medicationName}: confirma cuántas tabletas llegaron.'),
              const SizedBox(height: 12),
              StepperRow(
                label: 'Recibidas',
                value: amount,
                min: 1,
                max: 1000,
                step: 5,
                onChanged: (v) => setState(() => amount = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok == true) store.markRefillReceived(r.id, amount);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final isAdmin = store.isCaregiverAdmin; // la familia paga por medio de su administrador

    final lines = <String>[
      'Solicitada: ${fmtDateTime(r.createdAt)}',
      if (r.authorizedAt != null) 'Autorizada por ${r.authorizedBy ?? '-'}: ${fmtDateTime(r.authorizedAt!)}',
      if (r.paidAt != null) 'Pago confirmado: ${fmtDateTime(r.paidAt!)}',
      if (r.orderedAt != null) 'Pedido enviado: ${fmtDateTime(r.orderedAt!)}',
      if (r.status == RefillStatus.received) 'Recibida: ${fmtDateTime(r.updatedAt)}',
      if (r.status == RefillStatus.rejected) 'Rechazada: ${fmtDateTime(r.updatedAt)}',
    ];

    return CardBox(
      kind: r.status == RefillStatus.pending ? CardKind.warning : CardKind.plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.medicationName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Pill(refillStatusLabel(r.status), kind: _statusKind(r.status)),
          const SizedBox(height: 8),
          Text(
            '${r.quantity} tabletas · ${r.amount > 0 ? fmtMoney(r.amount, r.currency) : 'monto por definir al autorizar'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          for (final line in lines) Text(line, style: TextStyle(fontSize: 12, color: AppTheme.textSoft)),
          if (r.isOpen) const SizedBox(height: 10),
          ..._actions(context, store, isAdmin),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context, AppStore store, bool isAdmin) {
    switch (r.status) {
      case RefillStatus.pending:
        if (!isAdmin) {
          return [
            Text('Espera la autorización del cuidador administrador.', style: TextStyle(color: AppTheme.textSoft)),
          ];
        }
        return [
          AppButton(
            'Autorizar y pagar con PayPal',
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => AuthorizeRefillScreen(refillId: r.id))),
          ),
          const SizedBox(height: 8),
          AppButton('Rechazar', kind: BtnKind.secondary, onPressed: () => _reject(context, store)),
        ];
      case RefillStatus.awaitingPayment:
        if (!isAdmin) {
          return [
            Text(
              'El cuidador administrador debe completar el pago en PayPal.',
              style: TextStyle(color: AppTheme.textSoft),
            ),
          ];
        }
        return [
          AppButton('Pagar con PayPal', onPressed: () => _pay(context, store)),
          const SizedBox(height: 8),
          AppButton('Ya pagué', kind: BtnKind.secondary, onPressed: () => _paid(context, store)),
          TextButton(
            onPressed: () => _reject(context, store),
            child: const Text('Cancelar solicitud', style: TextStyle(color: AppTheme.alert)),
          ),
        ];
      case RefillStatus.paid:
        return [AppButton('Enviar pedido a la farmacia', onPressed: () => _sendOrder(context, store))];
      case RefillStatus.ordered:
        return [AppButton('Marcar como recibida', onPressed: () => _receive(context, store))];
      case RefillStatus.received:
      case RefillStatus.rejected:
        return const [];
    }
  }
}

/// Autorización de una reposición. El único método de pago disponible es PayPal.
class AuthorizeRefillScreen extends StatefulWidget {
  const AuthorizeRefillScreen({super.key, required this.refillId});
  final String refillId;

  @override
  State<AuthorizeRefillScreen> createState() => _AuthorizeRefillScreenState();
}

class _AuthorizeRefillScreenState extends State<AuthorizeRefillScreen> {
  late int _qty;
  late final TextEditingController _amount;
  String? _error;

  double get _unitPrice {
    final store = context.read<AppStore>();
    final r = store.refillById(widget.refillId);
    if (r == null) return 0;
    for (final m in store.data.medications) {
      if (m.id == r.medicationId) return m.unitPrice;
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    final r = context.read<AppStore>().refillById(widget.refillId);
    _qty = r?.quantity ?? 1;
    _amount = TextEditingController(text: (r != null && r.amount > 0) ? r.amount.toStringAsFixed(2) : '');
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _setQty(int v) {
    setState(() {
      _qty = v;
      final price = _unitPrice;
      if (price > 0) _amount.text = (v * price).toStringAsFixed(2);
    });
  }

  Future<void> _authorize() async {
    final store = context.read<AppStore>();
    final amount = double.tryParse(_amount.text.replaceAll(',', '.')) ?? 0;
    final error = store.authorizeRefill(widget.refillId, quantity: _qty, amount: amount);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final uri = store.paypalUri(store.refillById(widget.refillId)!);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    if (uri != null && !await _openLink(uri)) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo abrir PayPal. Usa "Pagar con PayPal" en la solicitud. $uri')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final r = store.refillById(widget.refillId);
    final pharmacy = store.data.pharmacy;

    if (r == null || r.status != RefillStatus.pending) {
      return Scaffold(
        appBar: AppBar(title: const Text('Autorizar reposición')),
        body: const EmptyHint('Esta solicitud ya no está pendiente.'),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Autorizar reposición')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.medicationName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text('Farmacia: ${pharmacy.name}', style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: StepperRow(label: 'Tabletas a pedir', value: _qty, min: 1, max: 1000, step: 5, onChanged: _setQty),
          ),
          const SizedBox(height: 12),
          LabeledField(
            'Monto a pagar (${pharmacy.currency})',
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: '0.00',
                helperText: _unitPrice > 0
                    ? 'Calculado con ${fmtMoney(_unitPrice, pharmacy.currency)} por tableta.'
                    : 'Escribe el monto de la cotización de la farmacia.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: Row(
              children: [
                const Icon(Icons.lock_outline, color: AppTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Método de pago', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        'PayPal (único método disponible)',
                        style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!pharmacy.hasPayPal)
            CardBox(
              kind: CardKind.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Falta la cuenta de PayPal de la farmacia', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  AppButton(
                    'Configurar PayPal de la farmacia',
                    kind: BtnKind.secondary,
                    onPressed: () => showDialog<void>(context: context, builder: (_) => const PharmacyDialog()),
                  ),
                ],
              ),
            )
          else
            Text(
              'Se abrirá PayPal para pagar a paypal.me/${pharmacy.paypalHandle}. '
              'La app no puede comprobar el pago automáticamente: al terminar, vuelve y toca «Ya pagué».',
              style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.alert, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          AppButton('Autorizar y pagar con PayPal', onPressed: pharmacy.hasPayPal ? _authorize : null),
        ],
      ),
    );
  }
}

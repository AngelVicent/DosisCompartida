import 'package:flutter/material.dart';

import 'models.dart';

class AppTheme {
  static bool highContrast = false;

  static const primary = Color(0xFF0F5C63);
  static const primaryLight = Color(0xFFE3F0F1);
  static const accent = Color(0xFFF2A541);
  static const alert = Color(0xFFB3261E);
  static const success = Color(0xFF2E7D32);
  static const background = Color(0xFFEEF3F4);
  static const border = Color(0xFFD3DDE0);
  static const warnBackground = Color(0xFFFFF6E8);
  static const successBackground = Color(0xFFEEF8EF);
  static const inputBorder = Color(0xFF9FB3BA);

  /// Degradado de la marca para encabezados y botones destacados.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0F5C63), Color(0xFF1A8C8C)],
  );

  static Color get text => highContrast ? Colors.black : const Color(0xFF1B2A33);
  static Color get textSoft => highContrast ? const Color(0xFF1B2A33) : const Color(0xFF5B6B75);

  static ThemeData build() {
    final scheme = ColorScheme.fromSeed(seedColor: primary)
        .copyWith(primary: primary, onPrimary: Colors.white, error: alert);
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: c, width: w),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: border(inputBorder, 1.5),
        enabledBorder: border(inputBorder, 1.5),
        focusedBorder: border(primary, 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFCDE8E6),
        elevation: 3,
        shadowColor: Colors.black26,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? primary : const Color(0xFF5B6B75),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(color: states.contains(WidgetState.selected) ? primary : const Color(0xFF5B6B75)),
        ),
      ),
      dividerColor: border(inputBorder, 1).borderSide.color,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
    );
  }
}

// ---------- Botones ----------

enum BtnKind { primary, secondary, danger }

class AppButton extends StatelessWidget {
  const AppButton(this.label, {super.key, this.onPressed, this.kind = BtnKind.primary});

  final String label;
  final VoidCallback? onPressed;
  final BtnKind kind;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    const textStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    final child = Text(label, textAlign: TextAlign.center);
    return SizedBox(
      width: double.infinity,
      child: kind == BtnKind.secondary
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                foregroundColor: AppTheme.primary,
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppTheme.primary, width: 1.5),
                shape: shape,
                textStyle: textStyle,
              ),
              child: child,
            )
          : FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: kind == BtnKind.danger ? AppTheme.alert : AppTheme.primary,
                foregroundColor: Colors.white,
                shape: shape,
                textStyle: textStyle,
              ),
              child: child,
            ),
    );
  }
}

// ---------- Tarjetas y chips ----------

enum CardKind { plain, highlighted, warning, success }

class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.kind = CardKind.plain,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final CardKind kind;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final (bg, stroke) = switch (kind) {
      CardKind.plain => (Colors.white, const Color(0xFFE4EBED)),
      CardKind.highlighted => (AppTheme.primaryLight, AppTheme.primary),
      CardKind.warning => (AppTheme.warnBackground, AppTheme.accent),
      CardKind.success => (AppTheme.successBackground, AppTheme.success),
    };
    return Material(
      color: bg,
      clipBehavior: Clip.antiAlias,
      elevation: kind == CardKind.plain && !AppTheme.highContrast ? 1.5 : 0,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: stroke, width: kind == CardKind.plain ? 1 : 2),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

enum PillKind { neutral, ok, warn, bad, on }

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.kind = PillKind.neutral});

  final String text;
  final PillKind kind;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (kind) {
      PillKind.neutral => (AppTheme.text, const Color(0xFFE8EEF0)),
      PillKind.ok => (AppTheme.success, const Color(0xFFDFF2E1)),
      PillKind.warn => (const Color(0xFF7A4A00), const Color(0xFFFFE9C2)),
      PillKind.bad => (AppTheme.alert, const Color(0xFFF8DCD9)),
      PillKind.on => (Colors.white, AppTheme.primary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class StepsBar extends StatelessWidget {
  const StepsBar(this.step, {super.key});
  final int step;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Paso $step de 3',
      child: Row(
        children: [
          for (var i = 1; i <= 3; i++)
            Expanded(
              child: Container(
                height: 6,
                margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                decoration: BoxDecoration(
                  color: i <= step ? AppTheme.primary : const Color(0xFFDBE4E7),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AppProgressBar extends StatelessWidget {
  const AppProgressBar(this.value, {super.key, this.low = false});
  final double value;
  final bool low;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 10,
        backgroundColor: const Color(0xFFE3E9EB),
        color: low ? AppTheme.accent : AppTheme.primary,
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textSoft),
      ),
    ),
  );
}

class LabeledField extends StatelessWidget {
  const LabeledField(this.label, this.child, {super.key});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSoft),
      ),
      const SizedBox(height: 4),
      child,
    ],
  );
}

/// Fila con etiqueta y botones - / + para valores enteros.
class StepperRow extends StatelessWidget {
  const StepperRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.step = 1,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text('$label: $value')),
        IconButton.outlined(
          onPressed: value - step >= min ? () => onChanged(value - step) : null,
          icon: const Icon(Icons.remove),
          tooltip: 'Menos',
        ),
        const SizedBox(width: 4),
        IconButton.outlined(
          onPressed: value + step <= max ? () => onChanged(value + step) : null,
          icon: const Icon(Icons.add),
          tooltip: 'Más',
        ),
      ],
    );
  }
}

/// Fotos de la interfaz (originales en img/, optimizadas en assets/img/).
class AppImages {
  static const care = 'assets/img/cuidado.jpg'; // cuidadora con adulta mayor
  static const pills = 'assets/img/pastillas.jpg'; // blísteres de colores
  static const hands = 'assets/img/manos.jpg'; // mano con tabletas y vaso de agua
}

/// Encabezado con foto, degradado de la marca encima y texto en blanco.
class PhotoBanner extends StatelessWidget {
  const PhotoBanner({
    super.key,
    required this.image,
    required this.title,
    this.subtitle,
    this.height = 150,
    this.radius = 18,
    this.alignment = Alignment.center,
    this.child,
  });

  final String image;
  final String title;
  final String? subtitle;
  final double height;
  final double radius;
  final Alignment alignment;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Colors.black45, blurRadius: 6)];
    // La altura es un mínimo: si el texto es grande (ajuste de accesibilidad) el banner crece y no se corta.
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              image,
              fit: BoxFit.cover,
              alignment: alignment,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const DecoratedBox(decoration: BoxDecoration(gradient: AppTheme.brandGradient)),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppTheme.primary.withValues(alpha: 0.05),
                    AppTheme.primary.withValues(alpha: 0.55),
                    const Color(0xFF0B3F44).withValues(alpha: 0.92),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      shadows: shadow,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(color: Colors.white, fontSize: 14, shadows: shadow),
                    ),
                  ?child,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Título pequeño de sección dentro de una lista.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSoft),
    ),
  );
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Indicaciones del medicamento (antes de comer, con agua, antes de dormir...).
/// Con [compact] se ven las etiquetas y la frase completa aparece al tocar. Si no hay etiquetas,
/// la frase se muestra siempre para no esconder la única indicación.
class InstructionsBox extends StatefulWidget {
  const InstructionsBox(this.med, {super.key, this.title = 'Antes de administrar', this.compact = false});

  final Medication med;
  final String title;
  final bool compact;

  @override
  State<InstructionsBox> createState() => _InstructionsBoxState();
}

class _InstructionsBoxState extends State<InstructionsBox> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final med = widget.med;
    if (!med.hasInstructions) return const SizedBox.shrink();
    final notes = med.notes.trim();
    final collapsible = widget.compact && med.conditions.isNotEmpty && notes.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: CardBox(
        kind: CardKind.warning,
        onTap: collapsible ? () => setState(() => _open = !_open) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline, size: 18, color: AppTheme.alert),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(widget.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                ),
                if (collapsible)
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    semanticLabel: _open ? 'Ocultar indicación completa' : 'Ver indicación completa',
                  ),
              ],
            ),
            if (med.conditions.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final c in med.conditions) Pill(c, kind: PillKind.warn)]),
            ],
            if (notes.isNotEmpty && (!collapsible || _open)) ...[
              const SizedBox(height: 6),
              Text(notes, style: const TextStyle(fontSize: 14)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Colores suaves para distinguir cada día de la semana (lunes = 1 ... domingo = 7).
class DayPalette {
  const DayPalette(this.band, this.tint, this.accent);

  final Color band; // franja del encabezado
  final Color tint; // fondo de la tarjeta del día
  final Color accent; // texto y borde del día actual

  static const _palettes = <DayPalette>[
    DayPalette(Color(0xFFBFD9F5), Color(0xFFEAF2FB), Color(0xFF2C5F94)), // lunes: azul
    DayPalette(Color(0xFFBFE3C8), Color(0xFFEAF6EE), Color(0xFF2F6B3F)), // martes: verde
    DayPalette(Color(0xFFFBE7A1), Color(0xFFFFF8E0), Color(0xFF7A5B00)), // miércoles: amarillo
    DayPalette(Color(0xFFD9C9F0), Color(0xFFF2ECFA), Color(0xFF5B3F8C)), // jueves: lila
    DayPalette(Color(0xFFF8CDB8), Color(0xFFFDEEE7), Color(0xFF8C4426)), // viernes: durazno
    DayPalette(Color(0xFFB5E2E6), Color(0xFFE6F5F6), Color(0xFF1F6B73)), // sábado: turquesa
    DayPalette(Color(0xFFF5C4D8), Color(0xFFFCEAF1), Color(0xFF8C2F56)), // domingo: rosa
  ];

  static DayPalette forWeekday(int weekday) => _palettes[(weekday - 1) % 7];
}

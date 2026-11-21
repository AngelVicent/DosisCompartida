import 'package:flutter/material.dart';

import '../theme.dart';

/// Vista de la persona cuidada. Aún no está terminada: por ahora solo explica lo que vendrá
/// (aviso diario por Alexa de quién viene y qué medicamentos tocan). No muestra datos del paciente.
class PatientComingSoonScreen extends StatelessWidget {
  const PatientComingSoonScreen({super.key});

  Widget _feature(IconData icon, String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(color: AppTheme.primaryLight, shape: BoxShape.circle),
          child: Icon(icon, color: AppTheme.primary, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text(text, style: TextStyle(fontSize: 14, color: AppTheme.textSoft)),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vista del paciente')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const PhotoBanner(
            image: AppImages.care,
            height: 220,
            alignment: Alignment(0.5, -0.3),
            title: 'Tu día, en voz alta',
            subtitle: 'Muy pronto con Alexa',
          ),
          const SizedBox(height: 14),
          const Center(child: Pill('Próximamente', kind: PillKind.warn)),
          const SizedBox(height: 10),
          const Text(
            'Tu asistente de voz para el día',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'Estamos preparando una vista sencilla para la persona cuidada, que se podrá conectar con Alexa.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: AppTheme.textSoft),
          ),
          const SizedBox(height: 20),
          CardBox(
            kind: CardKind.highlighted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.record_voice_over_outlined, size: 18, color: AppTheme.primary),
                    SizedBox(width: 6),
                    Text('Así sonará (ejemplo)', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '"Buenos días. Hoy te acompaña Ana de 8 de la mañana a 4 de la tarde. '
                  'A la 1 toca tu Metformina, 30 minutos antes de comer."',
                  style: TextStyle(fontSize: 15, fontStyle: FontStyle.italic, color: AppTheme.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _feature(Icons.wb_sunny_outlined, 'Aviso de cada mañana', 'Qué cuidador viene hoy y en qué horario.'),
          _feature(
            Icons.medication_outlined,
            'Medicamentos en voz alta',
            'Qué toca a cada hora y sus indicaciones, como tomarlo con agua o antes de comer.',
          ),
          _feature(
            Icons.check_circle_outline,
            'Confirmar por voz',
            'Decir "ya me la tomé" para que los cuidadores y el médico lo vean.',
          ),
          const SizedBox(height: 8),
          AppButton('Volver', kind: BtnKind.secondary, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}

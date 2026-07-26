import 'package:flutter/material.dart' hide Flow;
import '../models/measurement_data.dart';
import '../main.dart';

class CalibrationModeScreen extends StatelessWidget {
  final MeasurementSession session;
  const CalibrationModeScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('MeasureNow')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How would you like to measure your window?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            _ModeCard(
              icon: Icons.accessibility_new,
              title: 'Use my height',
              subtitle: 'Quick — just stand next to the window. '
                  'Best for a straight-on photo.',
              onTap: () {
                session.calibrationMode = CalibrationMode.personHeight;
                Flow.toHeightEntry(context, session);
              },
            ),
            const SizedBox(height: 16),
            _ModeCard(
              icon: Icons.credit_card,
              title: 'Use a reference card',
              subtitle: 'More precise, and tolerates an angled photo. '
                  'Tape a credit card or sheet of paper to the window.',
              onTap: () {
                session.calibrationMode = CalibrationMode.referenceTarget;
                Flow.toReferenceTargetSetup(context, session);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 32),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart' hide Flow;
import '../main.dart';
import '../models/measurement_data.dart';

class ReferenceTargetSetupScreen extends StatefulWidget {
  final MeasurementSession session;
  const ReferenceTargetSetupScreen({super.key, required this.session});

  @override
  State<ReferenceTargetSetupScreen> createState() => _ReferenceTargetSetupScreenState();
}

class _ReferenceTargetSetupScreenState extends State<ReferenceTargetSetupScreen> {
  late ReferenceTargetType _selected = widget.session.referenceTarget;
  final _recessController = TextEditingController();

  @override
  void dispose() {
    _recessController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose your reference target')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Tape a flat item of known size to the window (glass or frame), "
              "making sure all 4 corners are visible in the photo. "
              "A credit card is the most convenient for most people.",
              style: TextStyle(color: Colors.black87),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Where to tape it: for outside-mount curtains, tape the target '
                'to the wall or trim where the curtain rod will actually sit. '
                'For inside-recess mounts, tape it inside the recess itself, '
                'not on the glass — that keeps it in the same plane as what '
                "you're measuring.",
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
            ),
            const SizedBox(height: 20),
            ...ReferenceTargetType.values.map((t) => RadioListTile<ReferenceTargetType>(
                  title: Text(t.label),
                  subtitle: Text('${t.widthMm.toStringAsFixed(1)} × ${t.heightMm.toStringAsFixed(1)} mm'),
                  value: t,
                  groupValue: _selected,
                  onChanged: (v) => setState(() => _selected = v!),
                )),
            const SizedBox(height: 12),
            TextField(
              controller: _recessController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'If unsure, how deep is the window recess? (optional)',
                suffixText: 'cm',
                helperText: 'Leave blank if the target is taped right where the curtain will sit.',
                border: OutlineInputBorder(),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  widget.session.referenceTarget = _selected;
                  widget.session.recessDepthCm = double.tryParse(_recessController.text.trim());
                  Flow.toCaptureInstructions(context, widget.session);
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Continue'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

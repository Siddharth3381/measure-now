import 'package:flutter/material.dart' hide Flow;
import '../main.dart';
import '../models/measurement_data.dart';

class HeightEntryScreen extends StatefulWidget {
  final MeasurementSession session;
  const HeightEntryScreen({super.key, required this.session});

  @override
  State<HeightEntryScreen> createState() => _HeightEntryScreenState();
}

class _HeightEntryScreenState extends State<HeightEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _heightController = TextEditingController();
  final _shoeController = TextEditingController(text: '0');
  LengthUnit _unit = LengthUnit.cm;

  // Sanity bounds — catches fat-finger typos, not a medical judgement.
  static const double _minCm = 100;
  static const double _maxCm = 220;

  double? _toCm(String raw) {
    final v = double.tryParse(raw.trim());
    if (v == null) return null;
    if (_unit == LengthUnit.inches) return v * 2.54;
    return v;
  }

  String? _validateHeight(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Enter your height';
    final cm = _toCm(raw);
    if (cm == null) return 'Enter a valid number';
    if (cm < _minCm || cm > _maxCm) {
      return _unit == LengthUnit.cm
          ? 'Enter a height between ${_minCm.toInt()}–${_maxCm.toInt()} cm'
          : 'Enter a height between ${(_minCm / 2.54).toStringAsFixed(0)}–${(_maxCm / 2.54).toStringAsFixed(0)} in';
    }
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    widget.session.userHeightCm = _toCm(_heightController.text);
    widget.session.shoeHeightOffsetCm =
        double.tryParse(_shoeController.text.trim()) ?? 0;
    widget.session.unit = _unit;

    Flow.toCaptureInstructions(context, widget.session);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your height')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'We use your height as a scale reference to measure your '
                'window from a photo — no tape measure needed.',
                style: TextStyle(fontSize: 15, color: Colors.black87),
              ),
              const SizedBox(height: 24),
              SegmentedButton<LengthUnit>(
                segments: const [
                  ButtonSegment(value: LengthUnit.cm, label: Text('cm')),
                  ButtonSegment(value: LengthUnit.inches, label: Text('inches')),
                ],
                selected: {_unit},
                onSelectionChanged: (s) => setState(() => _unit = s.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _heightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Your height',
                  suffixText: _unit == LengthUnit.cm ? 'cm' : 'in',
                  border: const OutlineInputBorder(),
                ),
                validator: _validateHeight,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _shoeController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Shoe heel height (0 if barefoot/flat shoes)',
                  suffixText: _unit == LengthUnit.cm ? 'cm' : 'in',
                  border: const OutlineInputBorder(),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Continue'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

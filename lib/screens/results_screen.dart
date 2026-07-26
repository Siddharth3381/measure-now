import 'package:flutter/material.dart' hide Flow;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../models/measurement_data.dart';
import '../services/geometry_engine.dart';
import '../services/curtain_calculator.dart';

class ResultsScreen extends StatefulWidget {
  final MeasurementSession session;
  const ResultsScreen({super.key, required this.session});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  void _compute() {
    try {
      final geometry = GeometryEngine.compute(widget.session);
      CurtainCalculator.applyTo(widget.session, geometry);
      setState(() {});
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;

    return Scaffold(
      appBar: AppBar(title: const Text('Your measurements')),
      body: _error != null
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Could not compute measurements: $_error',
                  style: const TextStyle(color: Colors.red)),
            )
          : s.recommendedCurtainWidthCm == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _resultCard('Window opening', [
                      _row('Width', '${s.windowWidthCm!.toStringAsFixed(1)} cm'),
                      _row('Height', '${s.windowHeightCm!.toStringAsFixed(1)} cm'),
                    ]),
                    const SizedBox(height: 16),
                    _resultCard('Recommended curtain', [
                      _row('Rod/track width', '${s.recommendedRodWidthCm!.toStringAsFixed(1)} cm'),
                      _row('Curtain fabric width', '${s.recommendedCurtainWidthCm!.toStringAsFixed(1)} cm'),
                      _row('Drop (length)', '${s.recommendedDropCm!.toStringAsFixed(1)} cm'),
                    ]),
                    if (s.warnings.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Card(
                        color: Colors.amber.shade50,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.warning_amber, color: Colors.amber, size: 20),
                                  SizedBox(width: 8),
                                  Text('Please double-check', style: TextStyle(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...s.warnings.map((w) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text('• $w'),
                                  )),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Card(
                      color: Colors.blueGrey.shade50,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'These measurements are a user-assisted estimate. We '
                          'recommend a ±2 cm safety allowance on fabric drop, '
                          'and confirming critical dimensions with a tape '
                          'measure before ordering custom-made curtains.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.picture_as_pdf),
                            label: const Text('Export PDF'),
                            onPressed: _exportPdf,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.share),
                            label: const Text('Share'),
                            onPressed: _share,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }

  Widget _resultCard(String title, List<Widget> rows) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            ...rows,
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _exportPdf() async {
    final pdf = pw.Document();
    final s = widget.session;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Column(
              // NOTE: the parameter is `crossAxisAlignment`, not `cross` —
              // `pw.Column` mirrors Flutter's Column API, and `cross` would
              // fail to compile.
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Header(
                  level: 0,
                  child: pw.Text(
                    'MeasureNow — Curtain Measurement Sheet',
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Text('Window width: ${s.windowWidthCm?.toStringAsFixed(1)} cm'),
                pw.Text('Window height: ${s.windowHeightCm?.toStringAsFixed(1)} cm'),
                pw.SizedBox(height: 12),
                pw.Text('Recommended rod/track width: ${s.recommendedRodWidthCm?.toStringAsFixed(1)} cm'),
                pw.Text('Recommended curtain fabric width: ${s.recommendedCurtainWidthCm?.toStringAsFixed(1)} cm'),
                pw.Text('Recommended drop: ${s.recommendedDropCm?.toStringAsFixed(1)} cm'),
                pw.SizedBox(height: 8),
                pw.Text('Style: ${s.curtainStyle.name}  |  Mount: ${s.mountType.name}'),
                if (s.warnings.isNotEmpty) ...[
                  pw.SizedBox(height: 16),
                  pw.Text('Please double-check:',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ...s.warnings.map((w) => pw.Bullet(text: w)),
                ],
                pw.SizedBox(height: 16),
                pw.Text(
                  'These measurements are a user-assisted estimate. We recommend '
                  'a \u00b12 cm safety allowance on fabric drop, and confirming '
                  'critical dimensions with a tape measure before ordering '
                  'custom-made curtains.',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  Future<void> _share() async {
    final s = widget.session;
    final text = 'MeasureNow — Curtain Measurements:\n'
        '• Window: ${s.windowWidthCm?.toStringAsFixed(1)} × ${s.windowHeightCm?.toStringAsFixed(1)} cm\n'
        '• Rod/track width: ${s.recommendedRodWidthCm?.toStringAsFixed(1)} cm\n'
        '• Curtain fabric width: ${s.recommendedCurtainWidthCm?.toStringAsFixed(1)} cm\n'
        '• Drop: ${s.recommendedDropCm?.toStringAsFixed(1)} cm\n'
        '• Style: ${s.curtainStyle.name} (${s.mountType.name})';

    await Share.share(text, subject: 'My MeasureNow Measurements');
  }
}

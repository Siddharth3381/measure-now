import 'package:flutter/material.dart' hide Flow;
import '../main.dart';
import '../models/measurement_data.dart';

class CaptureInstructionsScreen extends StatelessWidget {
  final MeasurementSession session;
  const CaptureInstructionsScreen({super.key, required this.session});

  static const _personChecklist = [
    ('Stand heel-to-wall', 'Back against the wall, directly beside the window frame — this keeps you and the window at the same distance from the camera.'),
    ('Stand straight', 'Head level, arms at your sides, looking at the camera.'),
    ('Full body in frame', 'Make sure your head and feet are both visible, along with all four corners of the window.'),
    ('Hold the phone level', 'The app will lock the shutter until the phone is vertical — this prevents distorted measurements.'),
  ];

  static const _targetChecklist = [
    ('Tape the target flat', 'Tape your card or paper directly to the window glass or frame, with no curl or overlap at the corners.'),
    ('All 4 corners visible', 'Make sure all four corners of the target and all four corners of the window are visible in the shot.'),
    ('A gentle angle is fine', 'Unlike the height method, this mode tolerates a shot taken somewhat off to the side — it doesn\'t need to be perfectly square-on.'),
    ('Keep the target legible', 'Avoid glare or shadow across the target so its corners are easy to pinpoint later.'),
  ];

  List<(String, String)> get _checklist =>
      session.calibrationMode == CalibrationMode.personHeight ? _personChecklist : _targetChecklist;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Before you shoot')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Posture diagram only applies to the person-height method.
            if (session.calibrationMode == CalibrationMode.personHeight)
              Center(
                child: SizedBox(
                  height: 160,
                  width: 220,
                  child: CustomPaint(painter: _PostureDiagramPainter()),
                ),
              )
            else
              Center(
                child: SizedBox(
                  height: 160,
                  width: 220,
                  child: CustomPaint(painter: _TargetDiagramPainter()),
                ),
              ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.separated(
                itemCount: _checklist.length,
                separatorBuilder: (_, __) => const Divider(height: 24),
                itemBuilder: (_, i) {
                  final (title, body) = _checklist[i];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_outline, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(body, style: const TextStyle(color: Colors.black54)),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.camera_alt),
                label: const Text("I'm ready — open camera"),
                onPressed: () => Flow.toCamera(context, session),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimal stick-figure + window outline so the instructions don't
/// depend on a bundled illustration asset.
class _PostureDiagramPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    // Window rectangle (right side)
    final windowRect = Rect.fromLTWH(size.width * 0.55, 10, size.width * 0.4, size.height - 20);
    canvas.drawRect(windowRect, paint);

    // Simple stick figure (left side)
    final cx = size.width * 0.2;
    final headCenter = Offset(cx, 22);
    canvas.drawCircle(headCenter, 12, paint);
    canvas.drawLine(Offset(cx, 34), Offset(cx, size.height - 30), paint); // torso
    canvas.drawLine(Offset(cx, 50), Offset(cx - 18, 80), paint); // left arm
    canvas.drawLine(Offset(cx, 50), Offset(cx + 18, 80), paint); // right arm
    canvas.drawLine(Offset(cx, size.height - 30), Offset(cx - 14, size.height - 5), paint);
    canvas.drawLine(Offset(cx, size.height - 30), Offset(cx + 14, size.height - 5), paint);

    // Floor line connecting figure and window base (same depth plane cue)
    final dashPaint = Paint()
      ..color = Colors.black38
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(cx - 14, size.height - 5),
      Offset(windowRect.left, windowRect.bottom),
      dashPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Simple diagram: a window rectangle with a small card taped near one
/// corner, for the reference-target flow.
class _TargetDiagramPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final windowPaint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final windowRect = Rect.fromLTWH(size.width * 0.15, 10, size.width * 0.7, size.height - 20);
    canvas.drawRect(windowRect, windowPaint);

    // Small card taped near the top-left corner of the window.
    final cardRect = Rect.fromLTWH(
      windowRect.left + 12,
      windowRect.top + 12,
      size.width * 0.18,
      size.height * 0.11,
    );
    final cardFill = Paint()..color = Colors.purple.shade100;
    final cardStroke = Paint()
      ..color = Colors.purple
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(cardRect, cardFill);
    canvas.drawRect(cardRect, cardStroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

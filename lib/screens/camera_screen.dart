import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:sensors_plus/sensors_plus.dart';
import '../main.dart';
import '../models/measurement_data.dart';

class CameraScreen extends StatefulWidget {
  final MeasurementSession session;
  const CameraScreen({super.key, required this.session});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  double _pitchDeg = 0;
  double _rollDeg = 0;

  // Exponential moving average smoothing for the raw accelerometer signal.
  // Without this, small hand tremor makes the tilt gate flicker open/closed
  // right around the threshold. alpha=0.15 trades a little lag for a lot
  // of stability — still responsive enough not to feel sluggish.
  static const double _emaAlpha = 0.15;

  // HARD GATE: shutter is disabled entirely outside this tolerance.
  // Keystoning becomes visually significant well before this point,
  // per the geometric error analysis in the architecture review.
  static const double _tiltToleranceDeg = 1.5;

  bool get _isLevel =>
      _pitchDeg.abs() <= _tiltToleranceDeg && _rollDeg.abs() <= _tiltToleranceDeg;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initTiltSensor();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();

    // Force the standard (wide, non-ultrawide) rear lens. On most phone
    // camera plugins the first back-facing entry is the main lens;
    // production code should match by lensDirection AND a known focal
    // length/sensor name rather than assuming list order, since some
    // devices expose ultra-wide as a separate CameraDescription.
    final mainLens = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    final controller = CameraController(
      mainLens,
      ResolutionPreset.veryHigh,
      enableAudio: false,
    );
    await controller.initialize();
    if (!mounted) return;
    setState(() => _controller = controller);
  }

  void _initTiltSensor() {
    _accelSub = accelerometerEventStream().listen((event) {
      // Convert gravity-vector accelerometer reading into approximate
      // pitch/roll in degrees. Good enough for a level-lock gate;
      // a production build should low-pass filter this signal to
      // avoid jitter flickering the gate open/closed.
      final rawPitch = _radToDeg(math.atan2(event.y, event.z));
      final rawRoll = _radToDeg(math.atan2(event.x, event.z));
      if (mounted) {
        setState(() {
          _pitchDeg = (_emaAlpha * rawPitch) + ((1 - _emaAlpha) * _pitchDeg);
          _rollDeg = (_emaAlpha * rawRoll) + ((1 - _emaAlpha) * _rollDeg);
        });
      }
    });
  }

  double _radToDeg(double rad) => rad * 180 / math.pi;

  Future<void> _capture() async {
    if (_controller == null || !_isLevel) return; // hard gate re-checked here too

    final file = await _controller!.takePicture();

    widget.session
      ..photoPath = file.path
      ..pitchDegreesAtCapture = _pitchDeg
      ..rollDegreesAtCapture = _rollDeg
      ..cameraLensUsed = 'main';

    // Decode off the UI isolate — a multi-megapixel JPEG decode can take
    // long enough to cause a visible stutter if run inline.
    final bytes = await File(file.path).readAsBytes();
    final decoded = await compute(img.decodeImage, bytes);
    if (decoded != null) {
      widget.session
        ..photoWidthPx = decoded.width.toDouble()
        ..photoHeightPx = decoded.height.toDouble();
    }
    // Note: calibration_screen.dart also independently decodes the image
    // (via ui.instantiateImageCodec) to get display-vs-natural-size scaling
    // for marker placement. That's intentional duplication — the two
    // decodes serve different needs (raw dimensions here vs. a renderable
    // ui.Image there) — but if profiling shows it's costly, the decoded
    // width/height could be passed forward instead of re-decoding.

    if (!mounted) return;
    Flow.toCalibration(context, widget.session);
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: controller == null || !controller.value.isInitialized
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(controller),
                _buildGuideOverlay(),
                _buildTiltIndicator(),
                _buildShutterBar(),
              ],
            ),
    );
  }

  Widget _buildGuideOverlay() {
    // Static framing grid so the user knows roughly where to stand
    // relative to the frame. Purely visual — not used for any
    // measurement math, only for framing assistance.
    return const IgnorePointer(
      child: CustomPaint(
        painter: _FrameGuidePainter(),
        size: Size.infinite,
      ),
    );
  }

  Widget _buildTiltIndicator() {
    return Positioned(
      top: 50,
      left: 0,
      right: 0,
      child: Column(
        children: [
          Icon(
            _isLevel ? Icons.check_circle : Icons.error,
            color: _isLevel ? Colors.greenAccent : Colors.redAccent,
            size: 32,
          ),
          const SizedBox(height: 6),
          Text(
            _isLevel
                ? 'Level — ready to capture'
                : 'Tilt: ${_pitchDeg.toStringAsFixed(1)}° / ${_rollDeg.toStringAsFixed(1)}° — hold the phone flat/vertical',
            style: TextStyle(
              color: _isLevel ? Colors.greenAccent : Colors.redAccent,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildShutterBar() {
    return Positioned(
      bottom: 40,
      left: 0,
      right: 0,
      child: Center(
        child: GestureDetector(
          // onTap is null (i.e. disabled) whenever out of tolerance —
          // this is the actual hard gate, not just a visual dimming.
          onTap: _isLevel ? _capture : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isLevel ? Colors.white : Colors.white24,
              border: Border.all(
                color: _isLevel ? Colors.white : Colors.white38,
                width: 4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FrameGuidePainter extends CustomPainter {
  const _FrameGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // Vertical/horizontal thirds grid to help with framing by eye.
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), paint);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), paint);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), paint);
    canvas.drawLine(Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

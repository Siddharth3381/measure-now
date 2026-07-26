import 'package:flutter/material.dart';
import 'models/measurement_data.dart';
import 'screens/calibration_mode_screen.dart';
import 'screens/height_entry_screen.dart';
import 'screens/reference_target_setup_screen.dart';
import 'screens/capture_instructions_screen.dart';
import 'screens/camera_screen.dart';
import 'screens/calibration_screen.dart';
import 'screens/reference_calibration_screen.dart';
import 'screens/style_selector_screen.dart';
import 'screens/results_screen.dart';

void main() {
  runApp(const MeasureNowApp());
}

class MeasureNowApp extends StatelessWidget {
  const MeasureNowApp({super.key});

  @override
  Widget build(BuildContext context) {
    // A single MeasurementSession instance is threaded through every
    // screen via constructor injection — no global state library needed
    // for an MVP with a strictly linear flow.
    final session = MeasurementSession();

    return MaterialApp(
      title: 'MeasureNow',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF2E5339),
        useMaterial3: true,
      ),
      home: CalibrationModeScreen(session: session),
    );
  }
}

/// Route helper so each screen can push the next one without every
/// screen needing to know the whole flow graph.
class Flow {
  static void toHeightEntry(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => HeightEntryScreen(session: s),
    ));
  }

  static void toReferenceTargetSetup(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => ReferenceTargetSetupScreen(session: s),
    ));
  }

  static void toCaptureInstructions(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => CaptureInstructionsScreen(session: s),
    ));
  }

  static void toCamera(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => CameraScreen(session: s),
    ));
  }

  /// Dispatches to the correct calibration UI based on the mode chosen
  /// back on CalibrationModeScreen — person-height uses 6 markers,
  /// reference-target uses 8 (4 target + 4 window).
  static void toCalibration(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => s.calibrationMode == CalibrationMode.personHeight
          ? CalibrationScreen(session: s)
          : ReferenceCalibrationScreen(session: s),
    ));
  }

  static void toStyleSelector(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => StyleSelectorScreen(session: s),
    ));
  }

  static void toResults(BuildContext ctx, MeasurementSession s) {
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => ResultsScreen(session: s),
    ));
  }
}

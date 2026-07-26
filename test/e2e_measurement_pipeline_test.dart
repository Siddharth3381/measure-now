import 'package:flutter_test/flutter_test.dart';
import 'package:measure_now/models/measurement_data.dart';
import 'package:measure_now/services/geometry_engine.dart';
import 'package:measure_now/services/curtain_calculator.dart';

void main() {
  group('E2E measurement pipeline', () {
    test('person-height flow: inputs -> geometry -> curtain recommendation', () {
      final session = MeasurementSession()
        ..calibrationMode = CalibrationMode.personHeight
        ..userHeightCm = 175.0
        ..shoeHeightOffsetCm = 2.0 // effective height 173cm
        ..personHeadOrEyeMarker = PixelPoint(500, 200)
        ..personHeelMarker = PixelPoint(500, 719) // 519px tall -> ~0.3333 cm/px
        ..windowTopLeft = PixelPoint(200, 300)
        ..windowTopRight = PixelPoint(800, 300)
        ..windowBottomRight = PixelPoint(800, 900)
        ..windowBottomLeft = PixelPoint(200, 900)
        ..mountType = MountType.outsideWall
        ..curtainStyle = CurtainStyle.pencilPleat;

      // NOTE: CurtainCalculator.applyTo (not .calculate) is the real API —
      // it's void and writes results directly onto `session`, mirroring
      // curtain_calculator.dart. It also copies windowWidthCm/HeightCm
      // from the GeometryResult itself, so no manual copy step is needed.
      final geometry = GeometryEngine.compute(session);
      CurtainCalculator.applyTo(session, geometry);

      // 600px / (519px / 173cm) = 600 * 0.33333... = 200.0cm, both axes,
      // since the window quad here is a perfect axis-aligned rectangle.
      expect(session.windowWidthCm, closeTo(200.0, 0.5));
      expect(session.windowHeightCm, closeTo(200.0, 0.5));

      // Outside-mount + pencil pleat: rod = 200 + 2*15 = 230cm;
      // fabric = 230 * 2.2 (pencil pleat fullness) + 8 (heading allowance) = 514cm;
      // drop = 200 + 15 (hem allowance) = 215cm.
      expect(session.recommendedRodWidthCm, closeTo(230.0, 0.5));
      expect(session.recommendedCurtainWidthCm!, greaterThan(session.recommendedRodWidthCm!));
      expect(session.recommendedDropCm, closeTo(215.0, 0.5));
    });

    test('reference-target flow: 1:1 pixel-to-mm rig sanity check', () {
      // Deliberately trivial rig where target pixel coordinates numerically
      // equal the target's real mm size (no rotation, no perspective) —
      // this isolates "does the pipeline wire together correctly" from
      // "does the DLT math survive real perspective skew", which is
      // already covered by the numerically-validated fixture in
      // reference_calibration_test.dart.
      final session = MeasurementSession()
        ..calibrationMode = CalibrationMode.referenceTarget
        ..referenceTarget = ReferenceTargetType.creditCard
        ..targetTopLeft = PixelPoint(100, 100)
        ..targetTopRight = PixelPoint(185.6, 100)
        ..targetBottomRight = PixelPoint(185.6, 153.98)
        ..targetBottomLeft = PixelPoint(100, 153.98)
        ..windowTopLeft = PixelPoint(0, 0)
        ..windowTopRight = PixelPoint(1000, 0)
        ..windowBottomRight = PixelPoint(1000, 1000)
        ..windowBottomLeft = PixelPoint(0, 1000)
        ..mountType = MountType.insideRecess
        ..curtainStyle = CurtainStyle.eyelet;

      final geometry = GeometryEngine.compute(session);
      CurtainCalculator.applyTo(session, geometry);

      expect(session.windowWidthCm, closeTo(100.0, 0.1));
      expect(session.windowHeightCm, closeTo(100.0, 0.1));

      // Inside-recess mount: no overhang applied, so rod width == window width.
      expect(session.recommendedRodWidthCm, closeTo(100.0, 0.1));
    });

    test('advisory recess-depth warning appears but does not alter the numbers', () {
      final session = MeasurementSession()
        ..calibrationMode = CalibrationMode.referenceTarget
        ..referenceTarget = ReferenceTargetType.creditCard
        ..recessDepthCm = 6.0 // matches the review's worked example
        ..targetTopLeft = PixelPoint(100, 100)
        ..targetTopRight = PixelPoint(185.6, 100)
        ..targetBottomRight = PixelPoint(185.6, 153.98)
        ..targetBottomLeft = PixelPoint(100, 153.98)
        ..windowTopLeft = PixelPoint(0, 0)
        ..windowTopRight = PixelPoint(1000, 0)
        ..windowBottomRight = PixelPoint(1000, 1000)
        ..windowBottomLeft = PixelPoint(0, 1000);

      final withRecess = GeometryEngine.compute(session);

      session.recessDepthCm = null;
      final withoutRecess = GeometryEngine.compute(session);

      // The warning is advisory only — it must never change the computed
      // dimensions, since we have no real distance measurement to justify
      // actually correcting anything.
      expect(withRecess.windowWidthCm, equals(withoutRecess.windowWidthCm));
      expect(withRecess.windowHeightCm, equals(withoutRecess.windowHeightCm));
      expect(withRecess.warnings.any((w) => w.contains('different depths')), isTrue);
      expect(withoutRecess.warnings.any((w) => w.contains('different depths')), isFalse);
    });
  });
}

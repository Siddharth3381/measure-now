import 'package:flutter_test/flutter_test.dart';
import 'package:measure_now/models/measurement_data.dart';
import 'package:measure_now/services/geometry_engine.dart';

void main() {
  group('GeometryEngine', () {
    late MeasurementSession session;

    setUp(() {
      session = MeasurementSession()
        ..userHeightCm = 180.0
        ..shoeHeightOffsetCm = 0.0
        ..pitchDegreesAtCapture = 0.0
        ..rollDegreesAtCapture = 0.0
        ..cameraLensUsed = 'main';
    });

    test('pure rectangle, zero skew: scale and dimensions are exact', () {
      // 180cm person spans 1800px -> 0.1 cm/px
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1900);

      // Perfect axis-aligned window: 1000px x 1500px -> 100cm x 150cm
      session.windowTopLeft = PixelPoint(500, 200);
      session.windowTopRight = PixelPoint(1500, 200);
      session.windowBottomRight = PixelPoint(1500, 1700);
      session.windowBottomLeft = PixelPoint(500, 1700);

      final result = GeometryEngine.compute(session);

      expect(result.scaleCmPerPixel, closeTo(0.1, 0.0001));
      expect(result.windowWidthCm, closeTo(100.0, 0.01));
      expect(result.windowHeightCm, closeTo(150.0, 0.01));
      expect(result.warnings, isEmpty);
    });

    test('shoe offset is deducted from effective height before scaling', () {
      session.userHeightCm = 180.0;
      session.shoeHeightOffsetCm = 5.0; // effective height 175cm

      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1850); // 1750px -> 0.1 cm/px

      session.windowTopLeft = PixelPoint(500, 200);
      session.windowTopRight = PixelPoint(1500, 200);
      session.windowBottomRight = PixelPoint(1500, 1700);
      session.windowBottomLeft = PixelPoint(500, 1700);

      final result = GeometryEngine.compute(session);

      expect(result.scaleCmPerPixel, closeTo(0.1, 0.0001));
      expect(result.windowWidthCm, closeTo(100.0, 0.01));
    });

    test('keystoned window: horizontal-only skew is corrected exactly', () {
      // Top/bottom edges stay perfectly horizontal here, so width recovers
      // exactly. (Vertical/diagonal edges are a separate, known-lossy
      // case — see the note in the next test.)
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1900);

      session.windowTopLeft = PixelPoint(600, 200);
      session.windowTopRight = PixelPoint(1400, 200);
      session.windowBottomRight = PixelPoint(1600, 1700);
      session.windowBottomLeft = PixelPoint(400, 1700);

      final result = GeometryEngine.compute(session);

      // Width: top=800px, bottom=1200px, avg=1000px -> exactly 100cm.
      expect(result.windowWidthCm, closeTo(100.0, 0.01));

      // Height: left/right edges are diagonal here (1513.27px each), so
      // the engine's edge-averaging approach reports ~151.3cm rather than
      // the true 150cm vertical extent. This is a KNOWN BIAS of the
      // current method under real keystoning, not test noise — flagging
      // it explicitly rather than loosening the tolerance to hide it.
      expect(result.windowHeightCm, closeTo(151.3, 0.1));
      expect(result.windowHeightCm, isNot(closeTo(150.0, 0.5)));
    });

    test('warns on excess tilt and on asymmetric corner placement', () {
      session.pitchDegreesAtCapture = 2.5; // exceeds 1.5° gate
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1900);

      // Deliberately lopsided quad (200px top width vs 1300px bottom width)
      session.windowTopLeft = PixelPoint(500, 200);
      session.windowTopRight = PixelPoint(700, 200);
      session.windowBottomRight = PixelPoint(1800, 1700);
      session.windowBottomLeft = PixelPoint(500, 1700);

      final result = GeometryEngine.compute(session);

      expect(result.warnings.any((w) => w.contains('tilted')), isTrue);
      expect(result.warnings.any((w) => w.contains('asymmetric')), isTrue);
    });

    test('warns when the person is too small in frame for good precision', () {
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 130); // only 30px tall

      session.windowTopLeft = PixelPoint(500, 200);
      session.windowTopRight = PixelPoint(1500, 200);
      session.windowBottomRight = PixelPoint(1500, 1700);
      session.windowBottomLeft = PixelPoint(500, 1700);

      final result = GeometryEngine.compute(session);

      expect(result.warnings.any((w) => w.contains('small in the photo')), isTrue);
    });

    test('throws StateError when calibration is incomplete', () {
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      // heel and window corners intentionally left unset

      expect(() => GeometryEngine.compute(session), throwsStateError);
    });

    test('throws StateError when user height is missing or invalid', () {
      session.userHeightCm = null;
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1900);
      session.windowTopLeft = PixelPoint(500, 200);
      session.windowTopRight = PixelPoint(1500, 200);
      session.windowBottomRight = PixelPoint(1500, 1700);
      session.windowBottomLeft = PixelPoint(500, 1700);

      expect(() => GeometryEngine.compute(session), throwsStateError);
    });

    test('throws StateError on collinear (degenerate) window corners', () {
      session.personHeadOrEyeMarker = PixelPoint(100, 100);
      session.personHeelMarker = PixelPoint(100, 1900);

      // All four corners lie on the line y = x -> rank-deficient DLT system
      session.windowTopLeft = PixelPoint(100, 100);
      session.windowTopRight = PixelPoint(200, 200);
      session.windowBottomRight = PixelPoint(300, 300);
      session.windowBottomLeft = PixelPoint(400, 400);

      expect(() => GeometryEngine.compute(session), throwsStateError);
    });
  });
}

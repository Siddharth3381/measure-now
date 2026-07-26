import 'dart:math' show sqrt;
import 'dart:ui';
import '../models/measurement_data.dart';
import 'homography_solver.dart';

/// Result of the geometry pass, before curtain-specific business rules
/// are applied (see curtain_calculator.dart).
class GeometryResult {
  final double windowWidthCm;
  final double windowHeightCm;
  final double scaleCmPerPixel;
  final List<String> warnings;

  GeometryResult({
    required this.windowWidthCm,
    required this.windowHeightCm,
    required this.scaleCmPerPixel,
    required this.warnings,
  });
}

/// Pure-Dart geometry engine. No AI/ML — deterministic photogrammetry only.
///
/// Method:
/// 1. Scale factor comes from the person's known real height vs. their
///    pixel height in the photo (heel marker to head/eye marker).
/// 2. The four window corner markers are perspective-corrected using a
///    planar homography (solved via Direct Linear Transform) so that
///    minor keystoning from a slightly off-axis shot doesn't skew the
///    result. This does NOT invent new metric information — it only
///    removes projective skew before we apply the person-based scale.
/// 3. Width/height are taken as the average of opposite rectified edges,
///    which cancels out small residual asymmetry.
///
/// IMPORTANT ASSUMPTION: person and window must be on the same depth
/// plane (enforced by "heels against the wall, beside the window frame"
/// capture instructions). This engine cannot detect depth/parallax error
/// on its own — that requires a second known-length reference in the
/// window's own plane (see Phase 2: reference-card two-plane calibration).
class GeometryEngine {
  static const double _tiltWarningThresholdDeg = 1.5;
  static const double _aspectDeviationWarningPct = 0.20;

  static GeometryResult compute(MeasurementSession session) {
    if (!session.hasWindowMarkers) {
      throw StateError('Cannot compute geometry: window corners not set.');
    }
    return session.calibrationMode == CalibrationMode.personHeight
        ? _computeFromPersonHeight(session)
        : _computeFromReferenceTarget(session);
  }

  static GeometryResult _computeFromPersonHeight(MeasurementSession session) {
    final warnings = <String>[];

    if (!session.hasPersonMarkers) {
      throw StateError('Cannot compute geometry: person markers missing.');
    }
    if (session.userHeightCm == null || session.userHeightCm! <= 0) {
      throw StateError('Cannot compute geometry: user height missing.');
    }

    // --- Tilt check (should already be gated at capture, this is a
    // defense-in-depth re-check using stored sensor readings) ---
    final pitch = session.pitchDegreesAtCapture ?? 0;
    final roll = session.rollDegreesAtCapture ?? 0;
    if (pitch.abs() > _tiltWarningThresholdDeg ||
        roll.abs() > _tiltWarningThresholdDeg) {
      warnings.add(
        'Photo was tilted (${pitch.toStringAsFixed(1)}°/${roll.toStringAsFixed(1)}°) '
        'at capture — measurement may be less accurate. Consider retaking.',
      );
    }
    if (session.cameraLensUsed != 'main') {
      warnings.add(
        'A non-standard lens was used — wide-angle lenses distort straight '
        'lines near the frame edge. Consider retaking with the main camera.',
      );
    }

    // --- Step 1: person-based scale factor ---
    final headOrEye = session.personHeadOrEyeMarker!.toOffset();
    final heel = session.personHeelMarker!.toOffset();
    final personPixelHeight = (heel.dy - headOrEye.dy).abs();

    if (personPixelHeight < 50) {
      warnings.add(
        'Person appears very small in the photo — try retaking closer '
        'to the subject for better precision.',
      );
    }

    double effectiveHeightCm = session.userHeightCm!;
    if (session.shoeHeightOffsetCm != null) {
      effectiveHeightCm -= session.shoeHeightOffsetCm!;
    }

    final scaleCmPerPixel = effectiveHeightCm / personPixelHeight;

    // --- Step 2: perspective-correct the window quad via homography ---
    final srcQuad = [
      session.windowTopLeft!.toOffset(),
      session.windowTopRight!.toOffset(),
      session.windowBottomRight!.toOffset(),
      session.windowBottomLeft!.toOffset(),
    ];

    // Estimate a working aspect ratio from the raw (unrectified) edges,
    // then rectify onto a canonical rectangle of that aspect ratio.
    final rawTopWidth = (srcQuad[1] - srcQuad[0]).distance;
    final rawBottomWidth = (srcQuad[2] - srcQuad[3]).distance;
    final rawLeftHeight = (srcQuad[3] - srcQuad[0]).distance;
    final rawRightHeight = (srcQuad[2] - srcQuad[1]).distance;

    final avgWidthPx = (rawTopWidth + rawBottomWidth) / 2;
    final avgHeightPx = (rawLeftHeight + rawRightHeight) / 2;

    // Flag if opposite edges disagree a lot — usually means a marker was
    // misplaced or the shot is significantly off-axis.
    final widthDeviation =
        (rawTopWidth - rawBottomWidth).abs() / avgWidthPx;
    final heightDeviation =
        (rawLeftHeight - rawRightHeight).abs() / avgHeightPx;
    if (widthDeviation > _aspectDeviationWarningPct ||
        heightDeviation > _aspectDeviationWarningPct) {
      warnings.add(
        'Window corners look asymmetric — please double-check marker '
        'placement on all four corners.',
      );
    }

    final dstRect = [
      const Offset(0, 0),
      Offset(avgWidthPx, 0),
      Offset(avgWidthPx, avgHeightPx),
      Offset(0, avgHeightPx),
    ];

    final homography = _solveHomography(srcQuad, dstRect);

    // Rectify each corner, then re-measure edges in the corrected space.
    final rectified = srcQuad.map((p) => _applyHomography(homography, p)).toList();
    final rectWidth = ((rectified[1] - rectified[0]).distance +
            (rectified[2] - rectified[3]).distance) /
        2;
    final rectHeight = ((rectified[3] - rectified[0]).distance +
            (rectified[2] - rectified[1]).distance) /
        2;

    final windowWidthCm = rectWidth * scaleCmPerPixel;
    final windowHeightCm = rectHeight * scaleCmPerPixel;

    return GeometryResult(
      windowWidthCm: windowWidthCm,
      windowHeightCm: windowHeightCm,
      scaleCmPerPixel: scaleCmPerPixel,
      warnings: warnings,
    );
  }

  /// Solves for the 3x3 homography matrix H such that H * src[i] ~ dst[i]
  /// for all 4 point correspondences, using the Direct Linear Transform.
  /// Returns a 3x3 matrix as a flat 9-element list, row-major, with h[8]=1.
  static List<double> _solveHomography(
    List<Offset> src,
    List<Offset> dst,
  ) {
    // Build the 8x8 linear system A*h = b (h33 fixed to 1).
    final a = List.generate(8, (_) => List<double>.filled(8, 0));
    final b = List<double>.filled(8, 0);

    for (int i = 0; i < 4; i++) {
      final x = src[i].dx, y = src[i].dy;
      final u = dst[i].dx, v = dst[i].dy;

      final row1 = i * 2;
      a[row1] = [x, y, 1, 0, 0, 0, -x * u, -y * u];
      b[row1] = u;

      final row2 = i * 2 + 1;
      a[row2] = [0, 0, 0, x, y, 1, -x * v, -y * v];
      b[row2] = v;
    }

    final h = _gaussianSolve(a, b);
    return [...h, 1.0];
  }

  /// Solves the linear system Ax = b via Gaussian elimination with
  /// partial pivoting. A is n x n, b is length n.
  static List<double> _gaussianSolve(List<List<double>> a, List<double> b) {
    final n = a.length;
    final m = List.generate(n, (i) => [...a[i], b[i]]);

    for (int col = 0; col < n; col++) {
      int pivot = col;
      for (int row = col + 1; row < n; row++) {
        if (m[row][col].abs() > m[pivot][col].abs()) pivot = row;
      }
      final tmp = m[col];
      m[col] = m[pivot];
      m[pivot] = tmp;

      if (m[col][col].abs() < 1e-12) {
        throw StateError(
          'Degenerate marker configuration — corners may be collinear.',
        );
      }

      for (int row = 0; row < n; row++) {
        if (row == col) continue;
        final factor = m[row][col] / m[col][col];
        for (int k = col; k <= n; k++) {
          m[row][k] -= factor * m[col][k];
        }
      }
    }

    return List.generate(n, (i) => m[i][n] / m[i][i]);
  }

  static Offset _applyHomography(List<double> h, Offset p) {
    final x = p.dx, y = p.dy;
    final wx = h[0] * x + h[1] * y + h[2];
    final wy = h[3] * x + h[4] * y + h[5];
    final w = h[6] * x + h[7] * y + h[8];
    return Offset(wx / w, wy / w);
  }

  // --- Reference-target (Phase 2) calibration path ---
  //
  // Unlike the person-height path, this does not rely on person and
  // window sharing a depth plane. Instead, the reference target (a card
  // or sheet of paper) is placed directly on the window's plane, and its
  // 4 known-size corners let us solve a homography straight from image
  // pixels to real-world millimeters. Window corners are then mapped
  // through that same homography.
  //
  // This still assumes the window corners are coplanar with the target
  // itself — taping the target to the window glass is a good approximation
  // for outside-mount curtains, less so for deep-reveal recessed windows,
  // where the frame may sit several cm behind the glass plane.
  static const double _tiltWarningThresholdDegLoose = 20.0;
  static const double _minTargetPixelSpan = 60.0;

  static GeometryResult _computeFromReferenceTarget(MeasurementSession session) {
    final warnings = <String>[];

    if (!session.hasTargetMarkers) {
      throw StateError('Cannot compute geometry: reference target markers missing.');
    }

    final pitch = session.pitchDegreesAtCapture ?? 0;
    final roll = session.rollDegreesAtCapture ?? 0;
    if (pitch.abs() > _tiltWarningThresholdDegLoose ||
        roll.abs() > _tiltWarningThresholdDegLoose) {
      warnings.add(
        'Camera angle was quite steep (${pitch.toStringAsFixed(1)}°/${roll.toStringAsFixed(1)}°) '
        '— for best accuracy, keep the shot under ~20° off-axis.',
      );
    }
    if (session.cameraLensUsed != 'main') {
      warnings.add(
        'A non-standard lens was used — wide-angle lenses distort straight '
        'lines near the frame edge. Consider retaking with the main camera.',
      );
    }

    final target = session.referenceTarget;
    final srcTarget = [
      session.targetTopLeft!,
      session.targetTopRight!,
      session.targetBottomRight!,
      session.targetBottomLeft!,
    ];
    final dstTargetMm = [
      PixelPoint(0, 0),
      PixelPoint(target.widthMm, 0),
      PixelPoint(target.widthMm, target.heightMm),
      PixelPoint(0, target.heightMm),
    ];

    // A small physical target occupying few pixels magnifies any
    // corner-placement error proportionally — flag it rather than
    // silently returning an imprecise result.
    final targetPixelWidth = (Offset(srcTarget[1].x, srcTarget[1].y) -
            Offset(srcTarget[0].x, srcTarget[0].y))
        .distance;
    if (targetPixelWidth < _minTargetPixelSpan) {
      warnings.add(
        'The reference target looks small in the photo — move the camera '
        'closer to it for better precision.',
      );
    }

    // Advisory-only recess-depth risk estimate. We do NOT attempt to
    // correct for this — doing so would require knowing the true
    // camera-to-subject distance, which isn't available on a typical
    // phone without a depth sensor. Instead we surface a rough,
    // explicitly-labeled estimate using an assumed typical shooting
    // distance, so the user can judge whether to re-tape the target
    // closer to the window plane rather than trusting a silent "fix".
    final recess = session.recessDepthCm;
    if (recess != null && recess > 0) {
      const assumedShootingDistanceCm = 250.0; // rough typical phone-to-window distance
      final estimatedErrorPct = (recess / assumedShootingDistanceCm) * 100;
      if (estimatedErrorPct > 1.0) {
        warnings.add(
          'Your target and window may be at different depths (~${recess.toStringAsFixed(0)} cm '
          'apart) — this can introduce roughly ${estimatedErrorPct.toStringAsFixed(1)}% error '
          '(assuming a typical ~${assumedShootingDistanceCm.toStringAsFixed(0)} cm shooting distance). '
          'For best accuracy, tape the target as close as possible to the window plane you\'re measuring.',
        );
      }
    }

    final h = HomographySolver.computeHomographyMatrix(srcTarget, dstTargetMm);

    final windowCornersPx = [
      session.windowTopLeft!,
      session.windowTopRight!,
      session.windowBottomRight!,
      session.windowBottomLeft!,
    ];
    final windowCornersMm =
        windowCornersPx.map((p) => HomographySolver.transformPoint(p, h)).toList();

    double distMm(PixelPoint a, PixelPoint b) {
      final dx = a.x - b.x, dy = a.y - b.y;
      return sqrt(dx * dx + dy * dy);
    }

    final topWidthMm = distMm(windowCornersMm[0], windowCornersMm[1]);
    final bottomWidthMm = distMm(windowCornersMm[3], windowCornersMm[2]);
    final leftHeightMm = distMm(windowCornersMm[0], windowCornersMm[3]);
    final rightHeightMm = distMm(windowCornersMm[1], windowCornersMm[2]);

    final widthMm = (topWidthMm + bottomWidthMm) / 2;
    final heightMm = (leftHeightMm + rightHeightMm) / 2;

    // Because the whole window quad has now been rectified into a true
    // metric plane, top/bottom and left/right edges should already agree
    // closely — a large deviation here usually means a marker (target or
    // window corner) was misplaced rather than genuine perspective skew.
    final widthDeviation = (topWidthMm - bottomWidthMm).abs() / widthMm;
    final heightDeviation = (leftHeightMm - rightHeightMm).abs() / heightMm;
    if (widthDeviation > _aspectDeviationWarningPct ||
        heightDeviation > _aspectDeviationWarningPct) {
      warnings.add(
        'Window corners look inconsistent after correction — please '
        'double-check marker placement on the target and window corners.',
      );
    }

    return GeometryResult(
      windowWidthCm: widthMm / 10.0,
      windowHeightCm: heightMm / 10.0,
      scaleCmPerPixel: double.nan, // not meaningful under a full homography
      warnings: warnings,
    );
  }

}

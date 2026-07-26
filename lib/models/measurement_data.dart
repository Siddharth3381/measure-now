import 'dart:ui';

/// Unit preference for all user-facing measurements.
enum LengthUnit { cm, inches }

/// Which calibration method this session uses to establish real-world scale.
enum CalibrationMode { personHeight, referenceTarget }

/// A known-size flat object the user places in the same plane as the
/// window (e.g. taped to the glass) to provide a coplanar metric reference,
/// instead of relying on person height + the co-planarity assumption.
enum ReferenceTargetType {
  creditCard(widthMm: 85.60, heightMm: 53.98, label: 'Credit / ID card'),
  a4Paper(widthMm: 210.0, heightMm: 297.0, label: 'A4 paper'),
  letterPaper(widthMm: 215.9, heightMm: 279.4, label: 'US Letter paper');

  final double widthMm;
  final double heightMm;
  final String label;

  const ReferenceTargetType({
    required this.widthMm,
    required this.heightMm,
    required this.label,
  });
}


/// Where the curtain will be mounted relative to the window opening.
enum MountType { insideRecess, outsideWall }

/// Curtain heading style — drives the fullness ratio lookup.
enum CurtainStyle { eyelet, pencilPleat, pinchPleat, tabTop, ripplefold }

/// A single (x, y) pixel marker placed by the user on the captured photo.
class PixelPoint {
  double x;
  double y;
  PixelPoint(this.x, this.y);

  Offset toOffset() => Offset(x, y);
}

/// All the raw inputs captured before any calculation happens.
class MeasurementSession {
  // Step 0: calibration method choice
  CalibrationMode calibrationMode = CalibrationMode.personHeight;
  ReferenceTargetType referenceTarget = ReferenceTargetType.creditCard;

  /// Optional: how far behind the target's plane the window frame/sill
  /// sits (e.g. taping the card to the glass while measuring a recessed
  /// frame a few cm behind it). This is advisory only — we have no way
  /// to measure true camera-to-subject distance on a typical phone, so
  /// it drives an estimated-risk warning, never a silent correction.
  double? recessDepthCm;

  // Step 1: user profile (personHeight mode only)
  double? userHeightCm;
  double? shoeHeightOffsetCm; // subtracted if user wore shoes
  LengthUnit unit = LengthUnit.cm;

  // Step 2/3: captured photo
  String? photoPath;
  double photoWidthPx = 0;
  double photoHeightPx = 0;

  // Step 4/5: sensor data captured at time of shot (for QA / warnings)
  double? pitchDegreesAtCapture;
  double? rollDegreesAtCapture;
  String cameraLensUsed = 'main'; // 'main' enforced, never 'ultraWide'

  // Step 6: manual calibration markers
  // personHeight mode:
  PixelPoint? personHeadOrEyeMarker;
  PixelPoint? personHeelMarker;
  // referenceTarget mode: 4 corners of the physical card/paper in the photo
  PixelPoint? targetTopLeft;
  PixelPoint? targetTopRight;
  PixelPoint? targetBottomRight;
  PixelPoint? targetBottomLeft;
  // both modes: 4 corners of the window opening
  PixelPoint? windowTopLeft;
  PixelPoint? windowTopRight;
  PixelPoint? windowBottomRight;
  PixelPoint? windowBottomLeft;

  // Step 7: style & mounting choices
  MountType mountType = MountType.outsideWall;
  CurtainStyle curtainStyle = CurtainStyle.pinchPleat;
  double overhangEachSideCm = 15;
  double poolingCm = 0; // 0 = break at floor, negative = above floor (sill)
  bool poolsOnFloor = false;

  // Step 8: computed results (filled in by GeometryEngine/CurtainCalculator)
  double? windowWidthCm;
  double? windowHeightCm;
  double? recommendedRodWidthCm;
  double? recommendedCurtainWidthCm;
  double? recommendedDropCm;
  List<String> warnings = [];

  bool get hasWindowMarkers =>
      windowTopLeft != null &&
      windowTopRight != null &&
      windowBottomRight != null &&
      windowBottomLeft != null;

  bool get hasPersonMarkers =>
      personHeadOrEyeMarker != null && personHeelMarker != null;

  bool get hasTargetMarkers =>
      targetTopLeft != null &&
      targetTopRight != null &&
      targetBottomRight != null &&
      targetBottomLeft != null;

  bool get hasAllCalibrationMarkers => calibrationMode == CalibrationMode.personHeight
      ? hasPersonMarkers && hasWindowMarkers
      : hasTargetMarkers && hasWindowMarkers;
}

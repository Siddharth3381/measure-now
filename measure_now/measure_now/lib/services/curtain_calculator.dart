import '../models/measurement_data.dart';
import 'geometry_engine.dart';

/// Fullness ratio and heading/hem allowances per curtain style.
/// These are configurable business constants — not derived from any model.
class _StyleSpec {
  final double fullnessRatio; // curtain fabric width = rod width * ratio
  final double headingAllowanceCm; // extra fabric consumed by the heading tape/tape
  const _StyleSpec(this.fullnessRatio, this.headingAllowanceCm);
}

const Map<CurtainStyle, _StyleSpec> _styleTable = {
  CurtainStyle.eyelet: _StyleSpec(1.8, 0),
  CurtainStyle.pencilPleat: _StyleSpec(2.2, 8),
  CurtainStyle.pinchPleat: _StyleSpec(2.0, 12),
  CurtainStyle.tabTop: _StyleSpec(1.6, 0),
  CurtainStyle.ripplefold: _StyleSpec(2.0, 5),
};

const double _standardHemAllowanceCm = 15; // bottom hem + top turn-under

class CurtainCalculator {
  /// Applies curtain-specific business rules on top of the raw geometry
  /// result and writes the final recommendation fields onto [session].
  static void applyTo(MeasurementSession session, GeometryResult geometry) {
    session.windowWidthCm = geometry.windowWidthCm;
    session.windowHeightCm = geometry.windowHeightCm;
    session.warnings = [...geometry.warnings];

    final spec = _styleTable[session.curtainStyle]!;

    // Rod/track width: window width + overhang on each side (so curtains
    // can stack clear of the glass when open), unless mounting inside
    // the recess, where overhang doesn't apply.
    final rodWidthCm = session.mountType == MountType.insideRecess
        ? geometry.windowWidthCm
        : geometry.windowWidthCm + (session.overhangEachSideCm * 2);

    final curtainWidthCm =
        (rodWidthCm * spec.fullnessRatio) + spec.headingAllowanceCm;

    // Drop: window height + hem/heading allowance, adjusted for pooling
    // (extra fabric puddling on the floor) or a deliberate above-floor break.
    double dropCm =
        geometry.windowHeightCm + _standardHemAllowanceCm;
    if (session.poolsOnFloor) {
      dropCm += session.poolingCm;
    } else if (session.poolingCm < 0) {
      // Negative pooling = curtain finishes above the floor (e.g. sill length)
      dropCm += session.poolingCm;
    }

    session.recommendedRodWidthCm = rodWidthCm;
    session.recommendedCurtainWidthCm = curtainWidthCm;
    session.recommendedDropCm = dropCm;
  }
}

import '../models/measurement_data.dart';

/// Solves and applies a planar homography mapping image pixel coordinates
/// to real-world millimeter coordinates, given 4 point correspondences
/// (the 4 corners of a known-size reference target, e.g. a credit card).
///
/// This is deliberately self-contained — no vector_math / generic linear
/// algebra package is used, since none ships a general NxN solver. Gaussian
/// elimination with partial pivoting on the 8x8 DLT system is simple enough
/// to write directly and easy to unit test.
///
/// IMPORTANT ASSUMPTION: this only recovers correct metric measurements for
/// points that lie in the SAME PLANE as the 4 reference corners. If the
/// window corners are not coplanar with the reference target (e.g. the
/// target is taped to the glass but the window frame/reveal sits at a
/// different depth), there will be residual error proportional to that
/// depth offset — this eliminates the *person-height* co-planarity
/// assumption, it doesn't eliminate the need for a co-planarity assumption
/// entirely.
class HomographySolver {
  /// Computes the 3x3 homography H (as a flat 9-element row-major list,
  /// h[8] normalized to 1.0) mapping [src] pixel points to [dst] world
  /// points, using 4 point correspondences.
  static List<double> computeHomographyMatrix(
    List<PixelPoint> src,
    List<PixelPoint> dst,
  ) {
    if (src.length != 4 || dst.length != 4) {
      throw ArgumentError('Homography requires exactly 4 point pairs.');
    }

    final a = List.generate(8, (_) => List<double>.filled(8, 0.0));
    final b = List<double>.filled(8, 0.0);

    for (int i = 0; i < 4; i++) {
      final u = src[i].x;
      final v = src[i].y;
      final x = dst[i].x;
      final y = dst[i].y;

      a[2 * i][0] = u;
      a[2 * i][1] = v;
      a[2 * i][2] = 1.0;
      a[2 * i][6] = -u * x;
      a[2 * i][7] = -v * x;
      b[2 * i] = x;

      a[2 * i + 1][3] = u;
      a[2 * i + 1][4] = v;
      a[2 * i + 1][5] = 1.0;
      a[2 * i + 1][6] = -u * y;
      a[2 * i + 1][7] = -v * y;
      b[2 * i + 1] = y;
    }

    final h8 = _solveGaussian(a, b);
    return [...h8, 1.0];
  }

  /// Transforms a single pixel point into world coordinates using the
  /// homography matrix produced by [computeHomographyMatrix].
  static PixelPoint transformPoint(PixelPoint pt, List<double> h) {
    final x = pt.x;
    final y = pt.y;

    final denominator = h[6] * x + h[7] * y + h[8];
    if (denominator.abs() < 1e-8) {
      throw StateError('Degenerate point transform (denominator ~ 0).');
    }

    final worldX = (h[0] * x + h[1] * y + h[2]) / denominator;
    final worldY = (h[3] * x + h[4] * y + h[5]) / denominator;

    return PixelPoint(worldX, worldY);
  }

  /// Gaussian elimination with partial pivoting for an n x n system Ax = b.
  static List<double> _solveGaussian(List<List<double>> a, List<double> b) {
    final n = b.length;
    final m = List.generate(n, (i) => List<double>.from(a[i])..add(b[i]));

    for (int i = 0; i < n; i++) {
      int maxRow = i;
      for (int k = i + 1; k < n; k++) {
        if (m[k][i].abs() > m[maxRow][i].abs()) maxRow = k;
      }
      final temp = m[i];
      m[i] = m[maxRow];
      m[maxRow] = temp;

      if (m[i][i].abs() < 1e-9) {
        throw StateError(
          'Singular matrix in homography calculation — target/window '
          'corners may be collinear or duplicated.',
        );
      }

      for (int k = i + 1; k < n; k++) {
        final c = -m[k][i] / m[i][i];
        for (int j = i; j <= n; j++) {
          if (i == j) {
            m[k][j] = 0.0;
          } else {
            m[k][j] += c * m[i][j];
          }
        }
      }
    }

    final x = List<double>.filled(n, 0.0);
    for (int i = n - 1; i >= 0; i--) {
      x[i] = m[i][n] / m[i][i];
      for (int k = i - 1; k >= 0; k--) {
        m[k][n] -= m[k][i] * x[i];
      }
    }
    return x;
  }
}

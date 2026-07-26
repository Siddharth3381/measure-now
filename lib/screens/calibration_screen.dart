import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../main.dart';
import '../models/measurement_data.dart';
import '../services/geometry_engine.dart';
import '../widgets/marker_overlay.dart';

class CalibrationScreen extends StatefulWidget {
  final MeasurementSession session;
  const CalibrationScreen({super.key, required this.session});

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

enum _MarkerKey {
  personHead,
  personHeel,
  windowTL,
  windowTR,
  windowBR,
  windowBL,
}

const _markerMeta = {
  _MarkerKey.personHead: ('Top of head / eye level', Colors.orange),
  _MarkerKey.personHeel: ('Heel / floor contact', Colors.deepOrange),
  _MarkerKey.windowTL: ('Window top-left', Colors.blue),
  _MarkerKey.windowTR: ('Window top-right', Colors.blue),
  _MarkerKey.windowBR: ('Window bottom-right', Colors.lightBlue),
  _MarkerKey.windowBL: ('Window bottom-left', Colors.lightBlue),
};

class _CalibrationScreenState extends State<CalibrationScreen> {
  // Marker positions in DISPLAYED-WIDGET coordinates. Converted to
  // original photo pixel coordinates only when saving to the session.
  final Map<_MarkerKey, Offset> _markers = {};
  _MarkerKey? _selected;
  Size? _naturalImageSize;
  Size _displaySize = Size.zero;

  String? _liveError;
  GeometryResult? _livePreview;

  @override
  void initState() {
    super.initState();
    _loadNaturalImageSize();
  }

  Future<void> _loadNaturalImageSize() async {
    final bytes = await File(widget.session.photoPath!).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    setState(() {
      _naturalImageSize =
          Size(frame.image.width.toDouble(), frame.image.height.toDouble());
    });
  }

  // --- Coordinate conversion between displayed widget space and the
  // original photo's pixel space (needed because the image is scaled
  // to fit the screen, but GeometryEngine must work in true pixels). ---
  Offset _toPhotoPixels(Offset displayed) {
    final sx = _naturalImageSize!.width / _displaySize.width;
    final sy = _naturalImageSize!.height / _displaySize.height;
    return Offset(displayed.dx * sx, displayed.dy * sy);
  }

  void _placeOrMove(_MarkerKey key, Offset displayedPos) {
    final clamped = Offset(
      displayedPos.dx.clamp(0, _displaySize.width),
      displayedPos.dy.clamp(0, _displaySize.height),
    );
    setState(() {
      _markers[key] = clamped;
      _selected = key;
    });
    _recomputeLivePreview();
  }

  void _nudgeSelected(Offset delta) {
    final key = _selected;
    if (key == null || _markers[key] == null) return;
    _placeOrMove(key, _markers[key]! + delta);
  }

  bool get _allPlaced => _MarkerKey.values.every((k) => _markers.containsKey(k));

  void _recomputeLivePreview() {
    if (!_allPlaced || _naturalImageSize == null) {
      _livePreview = null;
      return;
    }
    _writeMarkersToSession();
    try {
      final result = GeometryEngine.compute(widget.session);
      setState(() {
        _livePreview = result;
        _liveError = null;
      });
    } catch (e) {
      setState(() {
        _livePreview = null;
        _liveError = e.toString();
      });
    }
  }

  void _writeMarkersToSession() {
    final s = widget.session;
    Offset px(_MarkerKey k) => _toPhotoPixels(_markers[k]!);

    s.personHeadOrEyeMarker = PixelPoint(px(_MarkerKey.personHead).dx, px(_MarkerKey.personHead).dy);
    s.personHeelMarker = PixelPoint(px(_MarkerKey.personHeel).dx, px(_MarkerKey.personHeel).dy);
    s.windowTopLeft = PixelPoint(px(_MarkerKey.windowTL).dx, px(_MarkerKey.windowTL).dy);
    s.windowTopRight = PixelPoint(px(_MarkerKey.windowTR).dx, px(_MarkerKey.windowTR).dy);
    s.windowBottomRight = PixelPoint(px(_MarkerKey.windowBR).dx, px(_MarkerKey.windowBR).dy);
    s.windowBottomLeft = PixelPoint(px(_MarkerKey.windowBL).dx, px(_MarkerKey.windowBL).dy);
    s.photoWidthPx = _naturalImageSize!.width;
    s.photoHeightPx = _naturalImageSize!.height;
  }

  /// Seeds unset markers at reasonable default positions so the user is
  /// mostly nudging pins into place rather than placing all 6 from
  /// scratch on an empty photo.
  void _seedDefaultsIfEmpty() {
    if (_markers.isNotEmpty) return;
    final w = _displaySize.width, h = _displaySize.height;
    setState(() {
      _markers[_MarkerKey.personHead] = Offset(w * 0.18, h * 0.12);
      _markers[_MarkerKey.personHeel] = Offset(w * 0.18, h * 0.92);
      _markers[_MarkerKey.windowTL] = Offset(w * 0.55, h * 0.15);
      _markers[_MarkerKey.windowTR] = Offset(w * 0.85, h * 0.15);
      _markers[_MarkerKey.windowBR] = Offset(w * 0.85, h * 0.75);
      _markers[_MarkerKey.windowBL] = Offset(w * 0.55, h * 0.75);
    });
  }

  void _continue() {
    _writeMarkersToSession();
    Flow.toStyleSelector(context, widget.session);
  }

  @override
  Widget build(BuildContext context) {
    final photoFile = File(widget.session.photoPath!);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Place the markers'),
        actions: [
          if (_allPlaced)
            TextButton(
              onPressed: _continue,
              child: const Text('Continue', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _displaySize = Size(constraints.maxWidth, constraints.maxHeight);
                if (_naturalImageSize != null && _markers.isEmpty) {
                  WidgetsBinding.instance
                      .addPostFrameCallback((_) => _seedDefaultsIfEmpty());
                }
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Image.file(photoFile, fit: BoxFit.contain),
                    ),
                    for (final key in _MarkerKey.values)
                      if (_markers.containsKey(key))
                        DraggableMarker(
                          label: _markerMeta[key]!.$1,
                          color: _markerMeta[key]!.$2,
                          position: _markers[key]!,
                          isSelected: _selected == key,
                          onTapSelect: () => setState(() => _selected = key),
                          onDragUpdate: (pos) => _placeOrMove(key, pos),
                        ),
                    if (_selected != null && _markers[_selected!] != null)
                      MagnifierLoupe(
                        imageFile: photoFile,
                        focalPoint: _markers[_selected!]!,
                        displaySize: _displaySize,
                      ),
                  ],
                );
              },
            ),
          ),
          _buildBottomPanel(),
        ],
      ),
    );
  }

  Widget _buildBottomPanel() {
    return Container(
      color: Colors.grey.shade900,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _selected == null
                      ? 'Tap a marker to select, then drag or nudge it into place.'
                      : 'Selected: ${_markerMeta[_selected!]!.$1}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              NudgeDPad(onNudge: _nudgeSelected),
            ],
          ),
          const SizedBox(height: 8),
          if (_livePreview != null)
            Text(
              'Window: ${_livePreview!.windowWidthCm.toStringAsFixed(1)} cm × '
              '${_livePreview!.windowHeightCm.toStringAsFixed(1)} cm',
              style: const TextStyle(
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (_livePreview?.warnings.isNotEmpty ?? false)
            ..._livePreview!.warnings.map(
              (w) => Text(w, style: const TextStyle(color: Colors.amber, fontSize: 12)),
            ),
          if (_liveError != null)
            Text(_liveError!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
        ],
      ),
    );
  }
}

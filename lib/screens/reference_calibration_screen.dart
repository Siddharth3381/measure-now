import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Flow;
import '../main.dart';
import '../models/measurement_data.dart';
import '../services/geometry_engine.dart';
import '../widgets/marker_overlay.dart';

class ReferenceCalibrationScreen extends StatefulWidget {
  final MeasurementSession session;
  const ReferenceCalibrationScreen({super.key, required this.session});

  @override
  State<ReferenceCalibrationScreen> createState() => _ReferenceCalibrationScreenState();
}

enum _MarkerKey {
  targetTL,
  targetTR,
  targetBR,
  targetBL,
  windowTL,
  windowTR,
  windowBR,
  windowBL,
}

const _markerMeta = {
  _MarkerKey.targetTL: ('Target top-left', Colors.purple),
  _MarkerKey.targetTR: ('Target top-right', Colors.purple),
  _MarkerKey.targetBR: ('Target bottom-right', Colors.purpleAccent),
  _MarkerKey.targetBL: ('Target bottom-left', Colors.purpleAccent),
  _MarkerKey.windowTL: ('Window top-left', Colors.blue),
  _MarkerKey.windowTR: ('Window top-right', Colors.blue),
  _MarkerKey.windowBR: ('Window bottom-right', Colors.lightBlue),
  _MarkerKey.windowBL: ('Window bottom-left', Colors.lightBlue),
};

class _ReferenceCalibrationScreenState extends State<ReferenceCalibrationScreen> {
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
      _naturalImageSize = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
    });
  }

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
    PixelPoint px(_MarkerKey k) {
      final p = _toPhotoPixels(_markers[k]!);
      return PixelPoint(p.dx, p.dy);
    }

    s.targetTopLeft = px(_MarkerKey.targetTL);
    s.targetTopRight = px(_MarkerKey.targetTR);
    s.targetBottomRight = px(_MarkerKey.targetBR);
    s.targetBottomLeft = px(_MarkerKey.targetBL);
    s.windowTopLeft = px(_MarkerKey.windowTL);
    s.windowTopRight = px(_MarkerKey.windowTR);
    s.windowBottomRight = px(_MarkerKey.windowBR);
    s.windowBottomLeft = px(_MarkerKey.windowBL);
    s.photoWidthPx = _naturalImageSize!.width;
    s.photoHeightPx = _naturalImageSize!.height;
  }

  void _seedDefaultsIfEmpty() {
    if (_markers.isNotEmpty) return;
    final w = _displaySize.width, h = _displaySize.height;
    setState(() {
      // Small target seeded near a plausible corner of the frame.
      _markers[_MarkerKey.targetTL] = Offset(w * 0.60, h * 0.40);
      _markers[_MarkerKey.targetTR] = Offset(w * 0.68, h * 0.40);
      _markers[_MarkerKey.targetBR] = Offset(w * 0.68, h * 0.47);
      _markers[_MarkerKey.targetBL] = Offset(w * 0.60, h * 0.47);
      _markers[_MarkerKey.windowTL] = Offset(w * 0.20, h * 0.15);
      _markers[_MarkerKey.windowTR] = Offset(w * 0.85, h * 0.15);
      _markers[_MarkerKey.windowBR] = Offset(w * 0.85, h * 0.80);
      _markers[_MarkerKey.windowBL] = Offset(w * 0.20, h * 0.80);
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
                  WidgetsBinding.instance.addPostFrameCallback((_) => _seedDefaultsIfEmpty());
                }
                return Stack(
                  children: [
                    Positioned.fill(child: Image.file(photoFile, fit: BoxFit.contain)),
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
                        // Reference target corners are small on-screen —
                        // zoom in further than the person-mode default to
                        // compensate for the higher per-pixel sensitivity.
                        zoom: (_selected == _MarkerKey.targetTL ||
                                _selected == _MarkerKey.targetTR ||
                                _selected == _MarkerKey.targetBR ||
                                _selected == _MarkerKey.targetBL)
                            ? 4.5
                            : 2.5,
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
              style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold),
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

import 'dart:io';
import 'package:flutter/material.dart';

/// A single draggable calibration marker (dot + label) rendered on top
/// of the captured photo. Position is expressed in *displayed widget*
/// coordinates — the calibration screen is responsible for converting
/// to/from original photo pixel coordinates.
class DraggableMarker extends StatelessWidget {
  final String label;
  final Color color;
  final Offset position;
  final bool isSelected;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onTapSelect;

  const DraggableMarker({
    super.key,
    required this.label,
    required this.color,
    required this.position,
    required this.isSelected,
    required this.onDragUpdate,
    required this.onTapSelect,
  });

  static const double _dotSize = 20;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: position.dx - _dotSize / 2,
      top: position.dy - _dotSize / 2,
      child: GestureDetector(
        onTap: onTapSelect,
        onPanStart: (_) => onTapSelect(),
        onPanUpdate: (details) =>
            onDragUpdate(position + details.delta),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: _dotSize,
              height: _dotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withOpacity(0.85),
                border: Border.all(
                  color: isSelected ? Colors.white : Colors.black38,
                  width: isSelected ? 3 : 1.5,
                ),
                boxShadow: isSelected
                    ? [const BoxShadow(color: Colors.black45, blurRadius: 6)]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a zoomed-in circular preview of the photo around [focalPoint],
/// so the user can see exactly where their finger is placing the pin
/// without their fingertip blocking the target.
class MagnifierLoupe extends StatelessWidget {
  final File imageFile;
  final Offset focalPoint; // in displayed-widget coordinates
  final Size displaySize; // size of the rendered image widget
  final double zoom;

  const MagnifierLoupe({
    super.key,
    required this.imageFile,
    required this.focalPoint,
    required this.displaySize,
    this.zoom = 2.5,
  });

  static const double _loupeSize = 120;
  static const double _verticalOffset = 140; // shown above the fingertip

  @override
  Widget build(BuildContext context) {
    // Position the loupe above the touch point, clamped so it never
    // renders off the top of the screen.
    final top = (focalPoint.dy - _verticalOffset).clamp(0.0, double.infinity);

    return Positioned(
      left: (focalPoint.dx - _loupeSize / 2)
          .clamp(0.0, displaySize.width - _loupeSize),
      top: top,
      child: IgnorePointer(
        child: ClipOval(
          child: Container(
            width: _loupeSize,
            height: _loupeSize,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8)],
            ),
            child: OverflowBox(
              maxWidth: displaySize.width * zoom,
              maxHeight: displaySize.height * zoom,
              child: Transform.translate(
                // Shift the enlarged image so focalPoint stays centered
                // under the loupe regardless of where on the photo it is.
                offset: Offset(
                  _loupeSize / 2 - focalPoint.dx * zoom,
                  _loupeSize / 2 - focalPoint.dy * zoom,
                ),
                child: SizedBox(
                  width: displaySize.width * zoom,
                  height: displaySize.height * zoom,
                  child: Image.file(imageFile, fit: BoxFit.fill),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Arrow-pad for 1px (or configurable step) nudges of whichever marker
/// is currently selected — for precision beyond what a fingertip drag
/// can reliably achieve.
class NudgeDPad extends StatelessWidget {
  final ValueChanged<Offset> onNudge;
  final double step;

  const NudgeDPad({super.key, required this.onNudge, this.step = 1.0});

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, Offset delta) => IconButton(
          icon: Icon(icon, size: 20),
          onPressed: () => onNudge(delta),
          visualDensity: VisualDensity.compact,
        );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          arrow(Icons.keyboard_arrow_up, Offset(0, -step)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              arrow(Icons.keyboard_arrow_left, Offset(-step, 0)),
              const SizedBox(width: 28),
              arrow(Icons.keyboard_arrow_right, Offset(step, 0)),
            ],
          ),
          arrow(Icons.keyboard_arrow_down, Offset(0, step)),
        ],
      ),
    );
  }
}

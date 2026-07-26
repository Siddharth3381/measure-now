import 'package:flutter/material.dart' hide Flow;
import '../main.dart';
import '../models/measurement_data.dart';

class StyleSelectorScreen extends StatefulWidget {
  final MeasurementSession session;
  const StyleSelectorScreen({super.key, required this.session});

  @override
  State<StyleSelectorScreen> createState() => _StyleSelectorScreenState();
}

class _StyleSelectorScreenState extends State<StyleSelectorScreen> {
  late MountType _mount = widget.session.mountType;
  late CurtainStyle _style = widget.session.curtainStyle;
  late double _overhang = widget.session.overhangEachSideCm;
  bool _pools = false;
  double _poolingAmount = 0;

  static const _styleLabels = {
    CurtainStyle.eyelet: 'Eyelet',
    CurtainStyle.pencilPleat: 'Pencil pleat',
    CurtainStyle.pinchPleat: 'Pinch pleat',
    CurtainStyle.tabTop: 'Tab top',
    CurtainStyle.ripplefold: 'Ripplefold',
  };

  void _continue() {
    final s = widget.session;
    s.mountType = _mount;
    s.curtainStyle = _style;
    s.overhangEachSideCm = _mount == MountType.outsideWall ? _overhang : 0;
    s.poolsOnFloor = _pools;
    s.poolingCm = _pools ? _poolingAmount : 0;
    Flow.toResults(context, s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Curtain style')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Mounting', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SegmentedButton<MountType>(
            segments: const [
              ButtonSegment(value: MountType.outsideWall, label: Text('Outside wall')),
              ButtonSegment(value: MountType.insideRecess, label: Text('Inside recess')),
            ],
            selected: {_mount},
            onSelectionChanged: (v) => setState(() => _mount = v.first),
          ),
          if (_mount == MountType.outsideWall) ...[
            const SizedBox(height: 16),
            Text('Overhang each side: ${_overhang.toStringAsFixed(0)} cm'),
            Slider(
              value: _overhang,
              min: 5,
              max: 30,
              divisions: 25,
              label: '${_overhang.toStringAsFixed(0)} cm',
              onChanged: (v) => setState(() => _overhang = v),
            ),
          ],
          const SizedBox(height: 24),
          const Text('Heading style', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: CurtainStyle.values.map((style) {
              final selected = _style == style;
              return ChoiceChip(
                label: Text(_styleLabels[style]!),
                selected: selected,
                onSelected: (_) => setState(() => _style = style),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          const Text('Length', style: TextStyle(fontWeight: FontWeight.bold)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pool fabric on the floor'),
            subtitle: const Text('Off = curtain breaks cleanly at the floor'),
            value: _pools,
            onChanged: (v) => setState(() => _pools = v),
          ),
          if (_pools) ...[
            Text('Pooling amount: ${_poolingAmount.toStringAsFixed(0)} cm'),
            Slider(
              value: _poolingAmount,
              min: 0,
              max: 20,
              divisions: 20,
              label: '${_poolingAmount.toStringAsFixed(0)} cm',
              onChanged: (v) => setState(() => _poolingAmount = v),
            ),
          ],
          const SizedBox(height: 32),
          FilledButton(
            onPressed: _continue,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('See my measurements'),
            ),
          ),
        ],
      ),
    );
  }
}

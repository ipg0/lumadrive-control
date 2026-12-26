import 'package:flutter/material.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/utils/car_positions.dart';
import 'package:lumadrive_control/widgets/layout/car_layout.dart'
    show CarSilhouettePainter, carDiagramAspectRatio, consoleContourPath;

/// A spatial overview, deliberately independent of live playback telemetry.
class LightingOverview extends StatelessWidget {
  const LightingOverview({
    super.key,
    required this.layout,
    required this.onOpen,
  });
  final List<MatrixLayout> layout;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Car layout with ${layout.length} placed lighting outputs',
    value: layout
        .map((row) => carPositionLabels[row.carPosition] ?? 'Location not set')
        .toSet()
        .join(', '),
    button: true,
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text('FRONT', style: Theme.of(context).textTheme.labelSmall),
              SizedBox(
                height: 300,
                width: 300 * carDiagramAspectRatio,
                child: CustomPaint(
                  key: const ValueKey('lighting-overview-car'),
                  painter: _CarOverviewPainter(
                    layout,
                    Theme.of(context).colorScheme,
                  ),
                ),
              ),
              if (layout.any(
                (row) => row.carPosition == CarPosition.POSITION_UNSPECIFIED,
              ))
                Text(
                  '${layout.where((row) => row.carPosition == CarPosition.POSITION_UNSPECIFIED).length} outputs need a location',
                ),
              const Text('Layout overview · tap to edit'),
              const Text(
                'Not live LED telemetry',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CarOverviewPainter extends CarSilhouettePainter {
  _CarOverviewPainter(this.layout, ColorScheme colors)
    : super(colors, showRoute: false);
  final List<MatrixLayout> layout;
  @override
  void paint(Canvas canvas, Size size) {
    super.paint(canvas, size);
    final occupied = layout.map((row) => row.carPosition).toSet();
    for (final part in consolePositions.where(occupied.contains)) {
      final path = consoleContourPath(size, part: part);
      canvas.drawPath(
        path,
        Paint()
          ..color = colors.primary.withValues(alpha: .16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final position in occupied) {
      final segment = _segments[position];
      if (segment == null) continue;
      Offset point(Offset p) => Offset(
        (.5 + (p.dx - .5) * 1.08) * size.width,
        (.5 + (p.dy - .5) * .92) * size.height,
      );
      canvas.drawLine(
        point(segment.$1),
        point(segment.$2),
        Paint()
          ..color = colors.primary.withValues(alpha: .16)
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        point(segment.$1),
        point(segment.$2),
        Paint()
          ..color = colors.primary
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CarOverviewPainter old) =>
      old.layout != layout || old.colors != colors;

  // Physical placement, independent of the protocol's enum ordering.
  static const _segments = <CarPosition, (Offset, Offset)>{
    CarPosition.DASH_LEFT: (Offset(.32, .415), Offset(.47, .425)),
    CarPosition.DASH_RIGHT: (Offset(.53, .425), Offset(.68, .415)),
    CarPosition.FRONT_LEFT_DOOR: (Offset(.265, .38), Offset(.265, .57)),
    CarPosition.FRONT_RIGHT_DOOR: (Offset(.735, .38), Offset(.735, .57)),
    CarPosition.REAR_LEFT_DOOR: (Offset(.265, .62), Offset(.265, .80)),
    CarPosition.REAR_RIGHT_DOOR: (Offset(.735, .62), Offset(.735, .80)),
    CarPosition.FRONT_LEFT_HANDLE: (Offset(.29, .41), Offset(.32, .41)),
    CarPosition.FRONT_RIGHT_HANDLE: (Offset(.68, .41), Offset(.71, .41)),
    CarPosition.REAR_LEFT_HANDLE: (Offset(.29, .66), Offset(.32, .66)),
    CarPosition.REAR_RIGHT_HANDLE: (Offset(.68, .66), Offset(.71, .66)),
    CarPosition.FRONT_LEFT_POCKET: (Offset(.30, .48), Offset(.30, .55)),
    CarPosition.FRONT_RIGHT_POCKET: (Offset(.70, .48), Offset(.70, .55)),
    CarPosition.REAR_LEFT_POCKET: (Offset(.30, .72), Offset(.30, .79)),
    CarPosition.REAR_RIGHT_POCKET: (Offset(.70, .72), Offset(.70, .79)),
    CarPosition.FRONT_LEFT_FOOTWELL: (Offset(.35, .48), Offset(.43, .48)),
    CarPosition.FRONT_RIGHT_FOOTWELL: (Offset(.57, .48), Offset(.65, .48)),
    CarPosition.REAR_LEFT_FOOTWELL: (Offset(.35, .68), Offset(.43, .68)),
    CarPosition.REAR_RIGHT_FOOTWELL: (Offset(.57, .68), Offset(.65, .68)),
    CarPosition.DASH_FULL: (Offset(.32, .415), Offset(.68, .415)),
  };
}

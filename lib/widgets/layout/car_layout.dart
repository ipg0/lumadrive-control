import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lumadrive_control/controllers/layout_editor_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/utils/car_positions.dart';
import 'package:lumadrive_control/widgets/layout/layout_output_editor.dart';

const carDiagramAspectRatio = 1 / 1.74;

/// Same drawing coordinates as the transformed car body, shared by both views.
Path consoleContourPath(
  Size size, {
  CarPosition part = CarPosition.CONSOLE_CONTOUR,
}) {
  Offset p(double x, double y) => Offset(
    (.5 + (x - .5) * 1.08) * size.width,
    (.5 + (y - .5) * .92) * size.height,
  );
  final start = p(.455, .425),
      left = p(.455, .665),
      bottomLeft = p(.455, .695),
      bottomRight = p(.545, .695),
      middle = p(.5, .695),
      right = p(.545, .665),
      end = p(.545, .425);
  final path = Path();
  if (part != CarPosition.CONSOLE_RIGHT) {
    path
      ..moveTo(start.dx, start.dy)
      ..lineTo(left.dx, left.dy)
      ..quadraticBezierTo(bottomLeft.dx, bottomLeft.dy, middle.dx, middle.dy);
  } else {
    path.moveTo(middle.dx, middle.dy);
  }
  if (part != CarPosition.CONSOLE_LEFT) {
    path
      ..quadraticBezierTo(bottomRight.dx, bottomRight.dy, right.dx, right.dy)
      ..lineTo(end.dx, end.dy);
  }
  return path;
}

class CarLayout extends StatefulWidget {
  final LayoutEditorController controller;
  final void Function(List<int>, CarPosition)? renameNode;
  const CarLayout({super.key, required this.controller, this.renameNode});
  @override
  State<CarLayout> createState() => _CarLayoutState();
}

class _CarLayoutState extends State<CarLayout> {
  int _pickerGeneration = 0;
  CarPosition get _position => widget.controller.selectedCarPosition;
  @override
  Widget build(BuildContext context) {
    final editor = widget.controller;
    final theme = Theme.of(context), colors = theme.colorScheme;
    final door = carDoorParts.entries
        .where((entry) => entry.value.contains(_position))
        .firstOrNull;
    final rows = editor.layout
        .where((row) => row.carPosition == _position)
        .toList();
    final unassigned = editor.layout
        .where((row) => row.carPosition == CarPosition.POSITION_UNSPECIFIED)
        .toList();
    final outputs =
        editor.snapshot?.outputs.where((o) => o.known && o.ready).toList() ??
        <LayoutOutput>[];
    final placedKeys = editor.layout.map(placementKey).toSet();
    final unplaced = outputs
        .where((output) => !placedKeys.contains(outputKey(output)))
        .toList();
    final needsLocation = unassigned.length + unplaced.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Place lights in your car',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Tap a location, then assign a light. Left and right are viewed from inside the car.',
              style: theme.textTheme.bodySmall,
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth,
                    height = width / carDiagramAspectRatio;
                Widget location(
                  CarPosition position,
                  String label,
                  double x,
                  double y, {
                  double size = 66,
                }) {
                  final buttonWidth = size * (width / 300).clamp(.75, 1.0);
                  final parts =
                      carDoorParts[position] ??
                      (dashPositions.contains(position)
                          ? [position, CarPosition.DASH_FULL]
                          : [position]);
                  final selected = parts.contains(_position);
                  final count = editor.layout
                      .where((row) => parts.contains(row.carPosition))
                      .length;
                  return Positioned(
                    left: (x * width - buttonWidth / 2).clamp(
                      0,
                      width - buttonWidth,
                    ),
                    top: y * height - 24,
                    width: buttonWidth,
                    child: Semantics(
                      label: carPositionLabels[position],
                      selected: selected,
                      child: OutlinedButton(
                        key: ValueKey('car-${position.value}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 6,
                          ),
                          backgroundColor: selected
                              ? colors.secondaryContainer.withValues(alpha: .96)
                              : colors.surfaceContainerHigh.withValues(
                                  alpha: .92,
                                ),
                          foregroundColor: selected
                              ? colors.onSecondaryContainer
                              : colors.onSurface,
                          side: BorderSide(
                            color: selected
                                ? colors.secondary
                                : colors.outlineVariant,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: editor.busy
                            ? null
                            : () => editor.selectCarPosition(position),
                        child: Text(
                          '$label${count == 0 ? '' : ' · $count'}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                  );
                }

                return SizedBox(
                  key: const ValueKey('car-diagram'),
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          key: const ValueKey('car-silhouette'),
                          painter: CarSilhouettePainter(
                            colors,
                            showConsoleContour: true,
                            consolePart: consolePositions.contains(_position)
                                ? _position
                                : null,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Text(
                          'FRONT',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      location(CarPosition.DASH_LEFT, 'Dash L', .37, .37),
                      location(CarPosition.DASH_RIGHT, 'Dash R', .63, .37),
                      location(
                        CarPosition.FRONT_LEFT_DOOR,
                        'Front L\ndoor',
                        .13,
                        .46,
                        size: 72,
                      ),
                      location(
                        CarPosition.FRONT_RIGHT_DOOR,
                        'Front R\ndoor',
                        .87,
                        .46,
                        size: 72,
                      ),
                      location(
                        CarPosition.REAR_LEFT_DOOR,
                        'Rear L\ndoor',
                        .13,
                        .75,
                        size: 72,
                      ),
                      location(
                        CarPosition.REAR_RIGHT_DOOR,
                        'Rear R\ndoor',
                        .87,
                        .75,
                        size: 72,
                      ),
                      location(
                        CarPosition.FRONT_LEFT_FOOTWELL,
                        'Front L\nfootwell',
                        .39,
                        .49,
                        size: 60,
                      ),
                      location(
                        CarPosition.FRONT_RIGHT_FOOTWELL,
                        'Front R\nfootwell',
                        .61,
                        .49,
                        size: 60,
                      ),
                      location(
                        CarPosition.REAR_LEFT_FOOTWELL,
                        'Rear L\nfootwell',
                        .39,
                        .68,
                        size: 60,
                      ),
                      location(
                        CarPosition.REAR_RIGHT_FOOTWELL,
                        'Rear R\nfootwell',
                        .61,
                        .68,
                        size: 60,
                      ),
                      Positioned(
                        bottom: 6,
                        left: 0,
                        right: 0,
                        child: Text(
                          'START: REAR LEFT  ·  END: REAR RIGHT',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey('car-console-contour'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: consolePositions.contains(_position)
                      ? colors.secondaryContainer
                      : null,
                ),
                onPressed: editor.busy
                    ? null
                    : () =>
                          editor.selectCarPosition(CarPosition.CONSOLE_CONTOUR),
                icon: const Icon(Icons.route_outlined),
                label: Text(
                  'Console contour${editor.layout.where((row) => consolePositions.contains(row.carPosition)).isEmpty ? '' : ' · ${editor.layout.where((row) => consolePositions.contains(row.carPosition)).length}'}',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              carPositionLabels[_position]!,
              style: theme.textTheme.titleSmall,
            ),
            if (consolePositions.contains(_position) ||
                dashPositions.contains(_position))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (part, label)
                        in (consolePositions.contains(_position)
                            ? [
                                (CarPosition.CONSOLE_CONTOUR, 'Full contour'),
                                (CarPosition.CONSOLE_LEFT, 'Left side'),
                                (CarPosition.CONSOLE_RIGHT, 'Right side'),
                              ]
                            : [
                                (CarPosition.DASH_FULL, 'Full width'),
                                (CarPosition.DASH_LEFT, 'Left side'),
                                (CarPosition.DASH_RIGHT, 'Right side'),
                              ]))
                      ChoiceChip(
                        label: Text(label),
                        selected: _position == part,
                        onSelected: editor.busy
                            ? null
                            : (_) => editor.selectCarPosition(part),
                      ),
                  ],
                ),
              ),
            if (consolePositions.contains(_position))
              Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '${consoleDirection(_position)} Use one strip for the full contour, or assign separate strips to the left and right sides.',
                ),
              ),
            if (door != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < door.value.length; i++)
                      ChoiceChip(
                        label: Text(['Door trim', 'Handle', 'Pocket'][i]),
                        selected: _position == door.value[i],
                        onSelected: editor.busy
                            ? null
                            : (_) => editor.selectCarPosition(door.value[i]),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text('Lights at this location', style: theme.textTheme.titleSmall),
            for (final row in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                selected: editor.selectedKey == placementKey(row),
                leading: const Icon(Icons.lightbulb_outline),
                title: Text(editor.titleFor(row)),
                subtitle: Text(
                  isPointSource(editor.outputFor(placementKey(row)))
                      ? 'RGB light'
                      : '${editor.lengthFor(row)} LEDs · ${row.from > row.to ? 'reversed' : 'forward'}',
                ),
                trailing: Icon(
                  editor.selectedKey == placementKey(row)
                      ? Icons.check_circle_outline
                      : Icons.chevron_right,
                ),
                onTap: () => editor.select(placementKey(row)),
              ),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('No lights assigned here yet. Choose one below.'),
              ),
            const SizedBox(height: 8),
            KeyedSubtree(
              key: ValueKey(
                'assign-car-output-${_position.value}-${editor.layout.length}',
              ),
              child: DropdownButtonFormField<String>(
                key: ValueKey(
                  'assign-car-selection-${_position.value}-$_pickerGeneration',
                ),
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Add or move a light here',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final output in outputs.where(
                    (output) =>
                        !(consolePositions.contains(_position) ||
                            _position == CarPosition.DASH_FULL) ||
                        !isPointSource(output),
                  ))
                    DropdownMenuItem(
                      value: outputKey(output),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              editor.displayOutputTitle(output),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (editor.layout
                                  .where(
                                    (row) =>
                                        placementKey(row) == outputKey(output),
                                  )
                                  .firstOrNull
                              case final placed?) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                placed.carPosition == _position
                                    ? 'Here'
                                    : placed.carPosition ==
                                          CarPosition.POSITION_UNSPECIFIED
                                    ? 'Unassigned'
                                    : 'In ${carPositionLabels[placed.carPosition]}',
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
                onChanged: editor.busy
                    ? null
                    : (key) {
                        if (key == null) return;
                        final output = outputs.firstWhere(
                          (output) => outputKey(output) == key,
                        );
                        editor.place(output);
                        editor.assignPosition(key, _position);
                        editor.select(key);
                        unawaited(editor.identify(key));
                        setState(() => _pickerGeneration++);
                      },
              ),
            ),
            if (editor.selected != null) ...[
              const Divider(height: 32),
              Text(
                editor.titleFor(editor.selected!),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                editor.selected!.carPosition == _position
                    ? 'Editing a light at this location'
                    : editor.selected!.carPosition ==
                          CarPosition.POSITION_UNSPECIFIED
                    ? 'Selected light has no car location'
                    : 'Selected light is at ${carPositionLabels[editor.selected!.carPosition]}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (editor.selected!.carPosition == _position &&
                  widget.renameNode != null)
                TextButton.icon(
                  key: const ValueKey('rename-layout-node'),
                  onPressed: () =>
                      widget.renameNode!(editor.selected!.nodeMac, _position),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Rename node'),
                ),
              if (editor.selected!.carPosition != _position) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('assign-selected-segment'),
                    onPressed: editor.busy
                        ? null
                        : () => editor.assignPosition(
                            editor.selectedKey!,
                            _position,
                          ),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: Text(
                      'Assign to ${carPositionLabels[_position]}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              LayoutOutputEditor(
                key: ValueKey('editor-${editor.selectedKey}'),
                controller: editor,
                advanced: false,
              ),
            ],
            if (needsLocation > 0) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '$needsLocation ${needsLocation == 1 ? 'light needs' : 'lights need'} a location',
                ),
                children: [
                  for (final row in unassigned)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(editor.titleFor(row)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => editor.select(placementKey(row)),
                    ),
                  for (final output in unplaced)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(editor.outputTitle(output)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: editor.busy
                          ? null
                          : () {
                              editor.place(output);
                              if (editor.selectedKey == outputKey(output)) {
                                unawaited(editor.identify(outputKey(output)));
                              }
                            },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared top-down car drawing for the placement editor and lighting overview.
class CarSilhouettePainter extends CustomPainter {
  final ColorScheme colors;
  final bool showRoute;
  final bool showConsoleContour;
  final CarPosition? consolePart;
  CarSilhouettePainter(
    this.colors, {
    this.showRoute = true,
    this.showConsoleContour = false,
    this.consolePart,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    RRect panel(
      double left,
      double top,
      double right,
      double bottom, {
      double radius = 5,
    }) => RRect.fromRectAndRadius(
      Rect.fromLTRB(left * w, top * h, right * w, bottom * h),
      Radius.circular(radius),
    );
    final seam = Paint()
      ..color = colors.outline.withValues(alpha: .48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // Keep the route outside this transform so it stays aligned with the
    // location controls.
    canvas.save();
    canvas.translate(w * .5, h * .5);
    canvas.scale(1.08, .92);
    canvas.translate(-w * .5, -h * .5);
    // Narrow tire edges stay tucked under the sedan's body in this top view.
    for (final x in [.225, .745]) {
      for (final y in [.215, .755]) {
        final tire = panel(x, y, x + .03, y + .10, radius: 3);
        canvas.drawRRect(tire, Paint()..color = const Color(0xff121217));
        canvas.drawRRect(tire, seam);
      }
    }
    // Mirrors protrude ahead of the front doors.
    for (final left in [true, false]) {
      final mirror = Path()
        ..moveTo((left ? .25 : .75) * w, .355 * h)
        ..lineTo((left ? .19 : .81) * w, .365 * h)
        ..quadraticBezierTo(
          (left ? .18 : .82) * w,
          .38 * h,
          (left ? .205 : .795) * w,
          .385 * h,
        )
        ..lineTo((left ? .25 : .75) * w, .375 * h)
        ..close();
      canvas.drawPath(mirror, Paint()..color = colors.surfaceContainerHighest);
      canvas.drawPath(mirror, seam);
    }
    final body = Path()
      ..moveTo(.34 * w, .085 * h)
      ..quadraticBezierTo(.5 * w, .07 * h, .66 * w, .085 * h)
      // Broad, gently rounded nose; long hood and nearly parallel shoulders.
      ..cubicTo(.72 * w, .09 * h, .75 * w, .13 * h, .755 * w, .20 * h)
      ..cubicTo(.765 * w, .31 * h, .755 * w, .40 * h, .75 * w, .49 * h)
      ..cubicTo(.75 * w, .60 * h, .76 * w, .72 * h, .75 * w, .84 * h)
      ..cubicTo(.745 * w, .91 * h, .72 * w, .94 * h, .66 * w, .945 * h)
      ..quadraticBezierTo(.5 * w, .955 * h, .34 * w, .945 * h)
      ..cubicTo(.28 * w, .94 * h, .255 * w, .91 * h, .25 * w, .84 * h)
      ..cubicTo(.24 * w, .72 * h, .25 * w, .60 * h, .25 * w, .49 * h)
      ..cubicTo(.245 * w, .40 * h, .235 * w, .31 * h, .245 * w, .20 * h)
      ..cubicTo(.25 * w, .13 * h, .28 * w, .09 * h, .34 * w, .085 * h)
      ..close();
    canvas.drawPath(body, Paint()..color = colors.surfaceContainer);
    canvas.drawPath(
      body,
      Paint()
        ..color = colors.outline.withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    // A fine highlight along the shoulders gives the top-down silhouette depth.
    canvas.drawPath(
      Path()
        ..moveTo(.275 * w, .23 * h)
        ..cubicTo(.255 * w, .36 * h, .255 * w, .68 * h, .265 * w, .81 * h)
        ..moveTo(.725 * w, .23 * h)
        ..cubicTo(.745 * w, .36 * h, .745 * w, .68 * h, .735 * w, .81 * h),
      Paint()
        ..color = colors.onSurface.withValues(alpha: .13)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
    // Plain hood seams; no marque-specific grille.
    canvas.drawPath(
      Path()
        ..moveTo(.32 * w, .14 * h)
        ..quadraticBezierTo(.30 * w, .23 * h, .31 * w, .30 * h)
        ..moveTo(.68 * w, .14 * h)
        ..quadraticBezierTo(.70 * w, .23 * h, .69 * w, .30 * h)
        ..moveTo(.31 * w, .30 * h)
        ..quadraticBezierTo(.5 * w, .285 * h, .69 * w, .30 * h),
      seam,
    );
    // Swept housings, two optical modules and a thin daytime-running light.
    // The muted lens details are decorative; cyan remains reserved for outputs.
    for (final mirrored in [false, true]) {
      canvas.save();
      if (mirrored) {
        canvas.translate(w, 0);
        canvas.scale(-1, 1);
      }
      final housing = Path()
        ..moveTo(.298 * w, .106 * h)
        ..quadraticBezierTo(.365 * w, .101 * h, .445 * w, .116 * h)
        ..lineTo(.433 * w, .141 * h)
        ..quadraticBezierTo(.355 * w, .132 * h, .269 * w, .159 * h)
        ..quadraticBezierTo(.275 * w, .126 * h, .298 * w, .106 * h)
        ..close();
      canvas.drawPath(housing, Paint()..color = colors.surface);
      canvas.drawPath(housing, seam);
      canvas.save();
      canvas.clipPath(housing);
      for (final x in [.315, .375]) {
        final module = panel(x, .12, x + .039, .137, radius: 2);
        canvas.drawRRect(module, Paint()..color = colors.outlineVariant);
        canvas.drawRRect(
          module,
          Paint()
            ..color = colors.onSurface.withValues(alpha: .5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .65,
        );
        canvas.drawLine(
          Offset((x + .008) * w, .127 * h),
          Offset((x + .031) * w, .127 * h),
          Paint()
            ..color = colors.onSurface.withValues(alpha: .7)
            ..strokeWidth = .8,
        );
      }
      final signature = Path()
        ..moveTo(.281 * w, .146 * h)
        ..lineTo(.298 * w, .115 * h)
        ..quadraticBezierTo(.36 * w, .111 * h, .427 * w, .122 * h)
        ..lineTo(.423 * w, .132 * h);
      canvas.drawPath(
        signature,
        Paint()
          ..color = colors.onSurface.withValues(alpha: .85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
      canvas.restore();
    }
    // Recessed cabin and dashboard, visible through the controls without
    // competing with their labels.
    final cabin = Path()
      ..moveTo(.32 * w, .395 * h)
      ..quadraticBezierTo(.5 * w, .415 * h, .68 * w, .395 * h)
      ..lineTo(.675 * w, .79 * h)
      ..quadraticBezierTo(.5 * w, .81 * h, .325 * w, .79 * h)
      ..close();
    canvas.drawPath(
      cabin,
      Paint()..color = colors.surface.withValues(alpha: .55),
    );
    canvas.drawPath(cabin, seam);
    canvas.drawPath(
      Path()
        ..moveTo(.32 * w, .415 * h)
        ..quadraticBezierTo(.5 * w, .435 * h, .68 * w, .415 * h),
      Paint()
        ..color = colors.outline.withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    final glass = Paint()..color = colors.outline.withValues(alpha: .12);
    final windshield = Path()
      ..moveTo(.30 * w, .315 * h)
      ..quadraticBezierTo(.5 * w, .295 * h, .70 * w, .315 * h)
      ..lineTo(.68 * w, .395 * h)
      ..quadraticBezierTo(.5 * w, .415 * h, .32 * w, .395 * h)
      ..close();
    canvas.drawPath(windshield, glass);
    canvas.drawPath(windshield, seam);
    // Side windows and door seams, rather than one undifferentiated capsule.
    for (final left in [true, false]) {
      final outer = left ? .255 : .745, inner = left ? .305 : .695;
      for (final y in [.405, .60]) {
        final window = Path()
          ..moveTo(outer * w, y * h)
          ..lineTo(inner * w, (y + .015) * h)
          ..lineTo(inner * w, (y + .145) * h)
          ..lineTo(outer * w, (y + .16) * h)
          ..close();
        canvas.drawPath(window, glass);
        canvas.drawPath(window, seam);
      }
      canvas.drawLine(
        Offset((left ? .25 : .75) * w, .585 * h),
        Offset(inner * w, .585 * h),
        seam,
      );
      for (final y in [.47, .70]) {
        canvas.drawRRect(
          panel(left ? .245 : .735, y, left ? .265 : .755, y + .035, radius: 2),
          Paint()..color = colors.outline.withValues(alpha: .65),
        );
      }
    }
    // Front bucket seats with headrests, rear bench, and center tunnel.
    for (final x in [.315, .545]) {
      final seat = panel(x, .51, x + .14, .65, radius: 9);
      canvas.drawRRect(
        seat,
        Paint()..color = colors.surfaceContainerHighest.withValues(alpha: .65),
      );
      canvas.drawRRect(seat, seam);
      final headrest = panel(x + .025, .495, x + .115, .525, radius: 4);
      canvas.drawRRect(
        headrest,
        Paint()..color = colors.surfaceContainerHighest,
      );
      canvas.drawRRect(headrest, seam);
      canvas.drawLine(
        Offset(x * w, .60 * h),
        Offset((x + .14) * w, .60 * h),
        seam,
      );
    }
    final bench = panel(.31, .71, .69, .795, radius: 7);
    canvas.drawRRect(
      bench,
      Paint()..color = colors.surfaceContainerHighest.withValues(alpha: .6),
    );
    canvas.drawRRect(bench, seam);
    final tunnel = panel(.475, .41, .525, .70, radius: 8);
    canvas.drawRRect(tunnel, Paint()..color = colors.surfaceContainerHigh);
    canvas.drawRRect(tunnel, seam);
    final steering = Paint()
      ..color = colors.outline.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset(.37 * w, .445 * h), .032 * w, steering);
    canvas.drawLine(
      Offset(.338 * w, .445 * h),
      Offset(.402 * w, .445 * h),
      steering,
    );
    final rearGlass = Path()
      ..moveTo(.325 * w, .81 * h)
      ..quadraticBezierTo(.5 * w, .825 * h, .675 * w, .81 * h)
      ..lineTo(.71 * w, .87 * h)
      ..quadraticBezierTo(.5 * w, .89 * h, .29 * w, .87 * h)
      ..close();
    canvas.drawPath(rearGlass, glass);
    canvas.drawPath(rearGlass, seam);
    // Two-part rear lenses wrap around the shoulders and extend onto the trunk.
    // Desaturated red identifies the lens without suggesting live brake output.
    const lensColor = Color(0xffb76b76);
    for (final mirrored in [false, true]) {
      canvas.save();
      if (mirrored) {
        canvas.translate(w, 0);
        canvas.scale(-1, 1);
      }
      final housing = Path()
        ..moveTo(.26 * w, .875 * h)
        ..quadraticBezierTo(.315 * w, .905 * h, .45 * w, .907 * h)
        ..lineTo(.447 * w, .935 * h)
        ..quadraticBezierTo(.33 * w, .937 * h, .282 * w, .918 * h)
        ..quadraticBezierTo(.266 * w, .905 * h, .26 * w, .875 * h)
        ..close();
      canvas.drawPath(housing, Paint()..color = colors.surface);
      canvas.drawPath(housing, seam);
      canvas.save();
      canvas.clipPath(housing);
      canvas.drawPath(
        housing,
        Paint()..color = lensColor.withValues(alpha: .12),
      );
      for (final inset in [0.0, .009]) {
        final ribbon = Path()
          ..moveTo(.274 * w, (.889 + inset) * h)
          ..quadraticBezierTo(
            .31 * w,
            (.921 + inset) * h,
            .434 * w,
            (.917 + inset) * h,
          );
        canvas.drawPath(
          ribbon,
          Paint()
            ..color = lensColor.withValues(alpha: inset == 0 ? .9 : .5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inset == 0 ? 1.6 : .8
            ..strokeCap = StrokeCap.round,
        );
      }
      // Small separate cells and a reverse-light insert inside the lens.
      for (final x in [.31, .335, .36]) {
        canvas.drawLine(
          Offset(x * w, .91 * h),
          Offset((x + .008) * w, .917 * h),
          Paint()
            ..color = lensColor.withValues(alpha: .7)
            ..strokeWidth = .8,
        );
      }
      canvas.drawLine(
        Offset(.407 * w, .93 * h),
        Offset(.434 * w, .93 * h),
        Paint()
          ..color = colors.onSurfaceVariant.withValues(alpha: .7)
          ..strokeWidth = .8,
      );
      canvas.restore();
      // A trunk-lid seam separates the outer lens from its inner extension.
      canvas.drawLine(
        Offset(.38 * w, .905 * h),
        Offset(.38 * w, .937 * h),
        Paint()
          ..color = colors.surface
          ..strokeWidth = 1.2,
      );
      canvas.restore();
    }
    canvas.restore();
    if (showConsoleContour) {
      canvas.drawPath(
        consoleContourPath(size),
        Paint()
          ..color = colors.outlineVariant
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final path = consoleContourPath(
        size,
        part: consolePart ?? CarPosition.CONSOLE_CONTOUR,
      );
      final color = consolePart != null
          ? colors.primary
          : colors.outlineVariant;
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = consolePart != null ? 2.5 : 1.4
          ..strokeCap = StrokeCap.round,
      );
      final metric = path.computeMetrics().first;
      for (final distance in [.23, .77]) {
        final tangent = metric.getTangentForOffset(metric.length * distance)!;
        final tip = tangent.position, back = tip - tangent.vector * 5;
        final normal = Offset(-tangent.vector.dy, tangent.vector.dx) * 3;
        canvas.drawPath(
          Path()
            ..moveTo((back + normal).dx, (back + normal).dy)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo((back - normal).dx, (back - normal).dy),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      }
    }
    if (!showRoute) return;
    final route = Path()
      ..moveTo(w * .17, h * .83)
      ..lineTo(w * .17, h * .14)
      ..quadraticBezierTo(w * .17, h * .06, w * .3, h * .06)
      ..lineTo(w * .7, h * .06)
      ..quadraticBezierTo(w * .83, h * .06, w * .83, h * .14)
      ..lineTo(w * .83, h * .83);
    canvas.drawPath(
      route,
      Paint()
        ..color = colors.primary.withValues(alpha: .48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    final arrow = Paint()
      ..color = colors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawPath(
      Path()
        ..moveTo(w * .17 - 5, h * .54 + 6)
        ..lineTo(w * .17, h * .54)
        ..lineTo(w * .17 + 5, h * .54 + 6),
      arrow,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .5 - 6, h * .06 - 5)
        ..lineTo(w * .5, h * .06)
        ..lineTo(w * .5 - 6, h * .06 + 5),
      arrow,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .83 - 5, h * .54 - 6)
        ..lineTo(w * .83, h * .54)
        ..lineTo(w * .83 + 5, h * .54 - 6),
      arrow,
    );
    canvas.drawCircle(
      Offset(w * .17, h * .83),
      5,
      Paint()..color = colors.primary,
    );
    canvas.drawCircle(
      Offset(w * .83, h * .83),
      5,
      Paint()..color = colors.secondary,
    );
  }

  @override
  bool shouldRepaint(covariant CarSilhouettePainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.showRoute != showRoute ||
      oldDelegate.showConsoleContour != showConsoleContour ||
      oldDelegate.consolePart != consolePart;
}

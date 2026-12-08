import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/widgets/node_card.dart';

void main() {
  final fontPath = Platform.environment['LAYOUT_TEST_FONT'];
  setUpAll(() async {
    if (fontPath == null) return;
    await (FontLoader(
      'Roboto',
    )..addFont(File(fontPath).readAsBytes().then(ByteData.sublistView))).load();
  });
  for (final width in [320.0, 372.0, 768.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('node address fits at width $width, text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const address = '30:76:f5:06:54:dc';
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: NodeCard(
                    title: 'Front left door',
                    subtitle: address,
                    online: false,
                    onPressed: () {},
                    actions: [
                      for (final icon in [
                        Icons.monitor_heart_outlined,
                        Icons.highlight_outlined,
                        Icons.edit_outlined,
                      ])
                        IconButton(onPressed: () {}, icon: Icon(icon)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final text = find.text(address);
        final paragraph = tester.renderObject<RenderParagraph>(text);
        if (fontPath != null) {
          // Ahem's square glyphs are wider than the phone font; use the same
          // optional real-font fixture as car_layout_test for line-fit checks.
          expect(
            paragraph.getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: address.length),
            ),
            hasLength(1),
          );
        }
        final card = tester.getRect(find.byType(ElevatedButton));
        final bounds = tester.getRect(text);
        expect(bounds.left - card.left, greaterThanOrEqualTo(16));
        expect(card.right - bounds.right, greaterThanOrEqualTo(12));
        expect(card.bottom - bounds.bottom, greaterThanOrEqualTo(12));
        for (final action in find.byType(IconButton).evaluate()) {
          final actionBounds = tester.getRect(find.byWidget(action.widget));
          expect(actionBounds.overlaps(bounds), isFalse);
          expect(card.contains(actionBounds.topLeft), isTrue);
          expect(card.contains(actionBounds.bottomRight), isTrue);
        }
        expect(find.text('Offline'), findsNothing);
        expect(find.text('Online'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

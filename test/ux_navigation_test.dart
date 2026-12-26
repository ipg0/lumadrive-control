import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/main_demo.dart';

void main() {
  setUpAll(() async {
    for (final font in {
      'Roboto': 'LAYOUT_TEST_FONT',
      'MaterialIcons': 'LAYOUT_TEST_ICONS',
    }.entries) {
      final path = Platform.environment[font.value];
      if (path == null) continue;
      final loader = FontLoader(font.key)
        ..addFont(File(path).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });

  testWidgets('tabs retain a rule form and use the same device session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 36);
    tester.view.viewPadding = const FakeViewPadding(top: 36);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const capture = ValueKey('ux-capture');
    await tester.pumpWidget(
      const RepaintBoundary(key: capture, child: DemoApplication()),
    );
    Future<void> settleIo() async {
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> screenshot(String name) async {
      final root = Platform.environment['UX_SCREENSHOT_DIR'];
      if (root == null) return;
      await tester.runAsync(() async {
        await Directory(root).create(recursive: true);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(capture),
        );
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$root/$name.png').writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    await settleIo();
    expect(find.text('Mode'), findsOneWidget);
    // The DEMO bar consumes the system inset once; the inner AppBar must not
    // reserve a second status-bar gap above the title.
    expect(tester.getTopLeft(find.text('Dashboard').first).dy, lessThan(96));
    await screenshot('light');
    await tester.tap(find.text('Scenarios').last);
    await settleIo();
    await tester.scrollUntilVisible(
      find.text('Ambient lighting'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Ambient lighting'), findsOneWidget);
    await screenshot('scenarios');
    await tester.ensureVisible(find.byKey(const ValueKey('matrix-entry-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ambient lighting'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('entry-name')),
      'Kept across tabs',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Layout').last);
    await settleIo();
    expect(find.text('Car view'), findsOneWidget);
    await screenshot('layout');
    await tester.tap(find.text('Scenarios').last);
    await settleIo();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('entry-name')))
          .controller!
          .text,
      'Kept across tabs',
    );
    await tester.tap(find.byTooltip('Back'));
    await settleIo();
    expect(find.text('Ambient lighting'), findsOneWidget);
    expect(find.text('Kept across tabs'), findsNothing);
    await tester.tap(find.text('Devices').last);
    await settleIo();
    expect(find.text('Update firmware'), findsOneWidget);
    await screenshot('devices');
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(1200, 900);
    await settleIo();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await settleIo();
    await tester.pumpAndSettle();
  });
}

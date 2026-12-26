import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/demo/demo_runtime.dart';
import 'package:lumadrive_control/demo/demo_shell.dart';
import 'package:lumadrive_control/main.dart' as app;

/// Developer entry point: flutter run -t lib/main_demo.dart
void main() {
  app.runLumadrive(const DemoApplication());
}

/// A reset replaces the entire scope, including routes, editors and stores.
/// In-flight saves from the previous session cannot repopulate the new stores.
class DemoApplication extends StatefulWidget {
  const DemoApplication({super.key, this.initialEmpty = false});
  final bool initialEmpty;
  @override
  State<DemoApplication> createState() => _DemoApplicationState();
}

class _DemoApplicationState extends State<DemoApplication> {
  int _generation = 0;
  bool _empty = false;
  @override
  void initState() {
    super.initState();
    _empty = widget.initialEmpty;
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    key: ValueKey(_generation),
    overrides: demoOverrides(empty: _empty),
    child: app.MyApp(
      builder: (context, child) => Overlay.wrap(
        child: DemoShell(
          onReset: (empty) => setState(() {
            _empty = empty;
            _generation++;
          }),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/routing/app_router.dart';
import 'package:mcp_toolkit/mcp_toolkit.dart';
import 'package:relative_time/relative_time.dart';

void main() {
  runLumadrive(const ProviderScope(child: MyApp()));
}

void runLumadrive(Widget app) {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      MCPToolkitBinding.instance
        ..initialize()
        ..initializeFlutterToolkit();
      runApp(app);
    },
    (error, stack) => MCPToolkitBinding.instance.handleZoneError(error, stack),
  );
}

class MyApp extends ConsumerWidget {
  final TransitionBuilder? builder;
  const MyApp({super.key, this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const canvasColor = Color(0xff11161e);
    const panelColor = Color(0xff1c232d);
    return MaterialApp.router(
      title: 'Lumadrive Control',
      builder: builder,
      theme: ThemeData(
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: const Color(0xff0be6f0),
              brightness: Brightness.dark,
            ).copyWith(
              primary: const Color(0xff60e8f1),
              onPrimary: const Color(0xff00363b),
              primaryContainer: const Color(0xff004e57),
              onPrimaryContainer: const Color(0xffa6f6fb),
              secondary: const Color(0xffefaaff),
              onSecondary: const Color(0xff4b125b),
              secondaryContainer: const Color(0xff652974),
              onSecondaryContainer: const Color(0xfff8d9ff),
              tertiary: const Color(0xffb8c2ff),
              onTertiary: const Color(0xff18286d),
              tertiaryContainer: const Color(0xff303f86),
              onTertiaryContainer: const Color(0xffdee1ff),
              surface: canvasColor,
              surfaceDim: canvasColor,
              surfaceBright: panelColor,
              surfaceContainerLowest: canvasColor,
              surfaceContainerLow: panelColor,
              surfaceContainer: panelColor,
              surfaceContainerHigh: panelColor,
              surfaceContainerHighest: panelColor,
              onSurface: const Color(0xffe6e9ef),
              onSurfaceVariant: const Color(0xffafb8c6),
              outline: const Color(0xff778393),
              outlineVariant: const Color(0xff364150),
            ),
        scaffoldBackgroundColor: canvasColor,
        appBarTheme: const AppBarTheme(
          backgroundColor: panelColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: const CardThemeData(
          color: panelColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: panelColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: panelColor,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: panelColor,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
        ),
        useMaterial3: true,
      ),
      routerConfig: ref.watch(appRouterProvider),
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        RelativeTimeLocalizations.delegate,
      ],
      supportedLocales: [const Locale('en')],
    );
  }
}

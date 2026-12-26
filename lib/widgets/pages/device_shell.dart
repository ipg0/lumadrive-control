import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';

class DeviceShell extends ConsumerWidget {
  const DeviceShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;
  static const paths = [
    '/device',
    '/device/matrix',
    '/device/layout',
    '/device/devices',
  ];
  static const labels = ['Dashboard', 'Scenarios', 'Layout', 'Devices'];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.auto_awesome_outlined,
    Icons.directions_car_outlined,
    Icons.hub_outlined,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void select(int index) {
      final owner =
          GoRouterState.of(context).uri.queryParameters['controller'] ??
          ref.read(bleControllerProvider).device?.remoteId;
      context.go(
        Uri(
          path: paths[index],
          queryParameters: owner == null ? null : {'controller': owner},
        ).toString(),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: Row(
            children: [
              if (wide)
                NavigationRail(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: select,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (var i = 0; i < labels.length; i++)
                      NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(labels[i]),
                      ),
                  ],
                ),
              Expanded(child: navigationShell),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: select,
                  destinations: [
                    for (var i = 0; i < labels.length; i++)
                      NavigationDestination(
                        icon: Icon(icons[i]),
                        label: labels[i],
                      ),
                  ],
                ),
        );
      },
    );
  }
}

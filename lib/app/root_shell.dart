import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../features/assistant/presentation/assistant_screen.dart';
import '../features/device/presentation/device_screen.dart';
import '../features/gallery/presentation/gallery_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../shared/responsive/breakpoints.dart';
import '../shared/widgets/nv.dart';

/// The frame around the four parts of the app.
///
/// A phone gets a bottom bar, a tablet and a desktop get a rail beside the
/// content. The pages themselves are the same widgets, and each keeps its state
/// while the person moves between them.
class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key});

  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell> {
  int _index = 0;

  static const List<_Destination> _destinations = <_Destination>[
    _Destination(label: 'Glasses', icon: Icons.visibility_outlined, selectedIcon: Icons.visibility),
    _Destination(label: 'Assistant', icon: Icons.graphic_eq_outlined, selectedIcon: Icons.graphic_eq),
    _Destination(label: 'Gallery', icon: Icons.photo_library_outlined, selectedIcon: Icons.photo_library),
    _Destination(label: 'Settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final window = Breakpoints.of(context);
    final pages = <Widget>[
      const DeviceScreen(),
      const AssistantScreen(),
      const GalleryScreen(),
      const SettingsScreen(),
    ];
    final body = IndexedStack(index: _index, children: pages);

    if (window == WindowClass.compact) {
      return Scaffold(
        body: SafeArea(bottom: false, child: body),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.background.withValues(alpha: 0.94),
            border: Border(top: BorderSide(color: palette.hairline)),
          ),
          child: SafeArea(
            top: false,
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (index) => setState(() => _index = index),
              destinations: <Widget>[
                for (final destination in _destinations)
                  NavigationDestination(
                    icon: Icon(destination.icon),
                    selectedIcon: Icon(destination.selectedIcon),
                    label: destination.label,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.background.withValues(alpha: 0.94),
                border: Border(right: BorderSide(color: palette.hairline)),
              ),
              child: NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: (index) => setState(() => _index = index),
                labelType: window == WindowClass.expanded
                    ? NavigationRailLabelType.all
                    : NavigationRailLabelType.selected,
                minWidth: 84,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: NvGlow(
                    size: 62,
                    opacity: 0.8,
                    child: NvGlassesMark(size: 34, stroke: 1.6, color: palette.ink),
                  ),
                ),
                destinations: <NavigationRailDestination>[
                  for (final destination in _destinations)
                    NavigationRailDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: Text(destination.label),
                    ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination({required this.label, required this.icon, required this.selectedIcon});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

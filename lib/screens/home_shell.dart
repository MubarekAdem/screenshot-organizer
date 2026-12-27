import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import 'organize_screen.dart';
import 'places_screen.dart';
import 'timeline_screen.dart';
import 'tools_screen.dart';

/// Adaptive navigation shell: NavigationBar on mobile, NavigationRail on tablet/desktop.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final OrganizerController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  void _openLocationInTimeline(String locationKey) {
    widget.controller
      ..clearFilters()
      ..setLocationFilter(locationKey);
    setState(() => _tabIndex = 0);
  }

  void _openCategoryInTimeline(ScreenshotCategory category) {
    widget.controller
      ..clearFilters()
      ..setCategoryFilter(category);
    setState(() => _tabIndex = 0);
  }

  void _openAppInTimeline(String app) {
    widget.controller
      ..clearFilters()
      ..setAppFilter(app);
    setState(() => _tabIndex = 0);
  }

  void _openAlbumInTimeline(String album) {
    widget.controller
      ..clearFilters()
      ..setAlbumFilter(album);
    setState(() => _tabIndex = 0);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (ctrl.isLoading) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(
                    ctrl.isGallerySupported
                        ? 'Scanning your gallery metadata...'
                        : 'Loading organizer...',
                    style: context.textStyles.bodySmall,
                  ),
                ],
              ),
            ),
          );
        }

        final pages = [
          TimelineScreen(controller: ctrl),
          PlacesScreen(
            controller: ctrl,
            onOpenLocationInTimeline: _openLocationInTimeline,
          ),
          OrganizeScreen(
            controller: ctrl,
            onOpenCategory: _openCategoryInTimeline,
            onOpenApp: _openAppInTimeline,
            onOpenAlbum: _openAlbumInTimeline,
          ),
          ToolsScreen(controller: ctrl),
        ];

        if (isWide) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tabIndex,
                    onDestinationSelected: (i) => setState(() => _tabIndex = i),
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 20),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.tokens.accent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.photo_library_outlined,
                          color: context.tokens.onAccent,
                          size: 22,
                        ),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.photo_library_outlined),
                        selectedIcon: Icon(Icons.photo_library_rounded),
                        label: Text('Gallery'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.location_on_outlined),
                        selectedIcon: Icon(Icons.location_on_rounded),
                        label: Text('Places'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.folder_outlined),
                        selectedIcon: Icon(Icons.folder_rounded),
                        label: Text('Organize'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.tune_outlined),
                        selectedIcon: Icon(Icons.tune_rounded),
                        label: Text('Tools'),
                      ),
                    ],
                  ),
                  VerticalDivider(width: 1, color: context.tokens.cardBorder),
                  Expanded(
                    child: IndexedStack(index: _tabIndex, children: pages),
                  ),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: IndexedStack(index: _tabIndex, children: pages),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.tokens.cardBorder)),
            ),
            child: NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.photo_library_outlined),
                  selectedIcon: Icon(Icons.photo_library_rounded),
                  label: 'Gallery',
                ),
                NavigationDestination(
                  icon: Icon(Icons.location_on_outlined),
                  selectedIcon: Icon(Icons.location_on_rounded),
                  label: 'Places',
                ),
                NavigationDestination(
                  icon: Icon(Icons.folder_outlined),
                  selectedIcon: Icon(Icons.folder_rounded),
                  label: 'Organize',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune_rounded),
                  label: 'Tools',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

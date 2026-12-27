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

  Future<void> _handleImport() async {
    final count = await widget.controller.importFromDevice();
    if (!mounted) return;
    if (count > 0) {
      setState(() => _tabIndex = 0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported & indexed $count screenshot(s)')),
      );
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (ctrl.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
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
          ),
          ToolsScreen(controller: ctrl),
        ];

        final fab = FloatingActionButton.extended(
          onPressed: ctrl.isImporting ? null : _handleImport,
          backgroundColor: context.tokens.accent,
          foregroundColor: context.tokens.onAccent,
          icon: ctrl.isImporting
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.tokens.onAccent,
                  ),
                )
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(ctrl.isImporting ? 'Reading...' : 'Import'),
        );

        if (isWide) {
          return Scaffold(
            floatingActionButton: fab,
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
                          Icons.photo_filter_outlined,
                          color: context.tokens.onAccent,
                          size: 22,
                        ),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.grid_view_outlined),
                        selectedIcon: Icon(Icons.grid_view_rounded),
                        label: Text('Timeline'),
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
          floatingActionButton: ctrl.isSelectionMode ? null : fab,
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
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: 'Timeline',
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

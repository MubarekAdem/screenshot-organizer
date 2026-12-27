import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../services/gallery_loader.dart';
import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/screenshot_cards.dart';
import 'detail_screen.dart';

/// Main chronological gallery view automatically synced from device photos & screenshots.
class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key, required this.controller});

  final OrganizerController controller;

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openDetail(ScreenshotItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailScreen(
          controller: widget.controller,
          itemId: item.id,
        ),
      ),
    );
  }

  String _groupLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff > 1 && diff < 7) return 'This Week';
    if (diff >= 7 && diff < 30) return 'This Month';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
  }

  Future<void> _showBulkCategoryPicker() async {
    final picked = await showModalBottomSheet<ScreenshotCategory>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('Move selected to category', style: ctx.textStyles.titleMedium),
            const SizedBox(height: 12),
            for (final cat in ScreenshotCategory.values)
              ListTile(
                leading: Icon(cat.icon, color: cat.tint),
                title: Text(cat.label),
                onTap: () => Navigator.pop(ctx, cat),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await widget.controller.assignCategoryToSelected(picked);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Moved items to ${picked.label}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final tokens = context.tokens;
    final items = ctrl.filteredItems;
    final hasActiveFilter = ctrl.searchQuery.isNotEmpty ||
        ctrl.quickFilter != QuickFilter.all ||
        ctrl.selectedCategory != null ||
        ctrl.selectedApp != null ||
        ctrl.selectedAlbum != null ||
        ctrl.selectedLocationKey != null;

    if (_searchController.text != ctrl.searchQuery) {
      _searchController.value = TextEditingValue(
        text: ctrl.searchQuery,
        selection: TextSelection.collapsed(offset: ctrl.searchQuery.length),
      );
    }

    final Map<String, List<ScreenshotItem>> groups = {};
    if (ctrl.sortOption == SortOption.newest ||
        ctrl.sortOption == SortOption.oldest) {
      for (final item in items) {
        final key = _groupLabel(item.takenAt);
        groups.putIfAbsent(key, () => []).add(item);
      }
    } else {
      groups['Sorted by ${ctrl.sortOption.label}'] = items;
    }

    final totalShown = ctrl.totalDevicePhotos > 0
        ? '${ctrl.allItems.length} of ${ctrl.totalDevicePhotos}'
        : '${ctrl.allItems.length}';

    return Column(
      children: [
        // Header or bulk selection bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: ctrl.isSelectionMode
              ? _SelectionBar(
                  count: ctrl.selectedIds.length,
                  onClear: ctrl.clearSelection,
                  onSelectAll: ctrl.selectAllFiltered,
                  onMove: _showBulkCategoryPicker,
                  onExportJson: () {
                    final subset = ctrl.allItems
                        .where((i) => ctrl.selectedIds.contains(i.id))
                        .toList();
                    Clipboard.setData(
                      ClipboardData(text: ctrl.exportCatalogJson(subset: subset)),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Copied JSON for ${subset.length} item(s)')),
                    );
                  },
                  onDelete: () async {
                    final count = ctrl.selectedIds.length;
                    await ctrl.deleteSelected();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Removed $count item(s) from organizer')),
                      );
                    }
                  },
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gallery', style: context.textStyles.headlineSmall),
                          Text(
                            '$totalShown photos · ${ctrl.totalScreenshots} screenshots · ${ctrl.totalWithGps} GPS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (ctrl.isGallerySupported)
                      IconButton(
                        tooltip: 'Refresh gallery',
                        onPressed: ctrl.refreshGallery,
                        icon: ctrl.isScanningGps
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.accent,
                                ),
                              )
                            : const Icon(Icons.refresh),
                      ),
                    IconButton(
                      tooltip: ctrl.isGridView
                          ? 'Switch to list view'
                          : 'Switch to grid view',
                      onPressed: ctrl.toggleViewMode,
                      icon: Icon(
                        ctrl.isGridView
                            ? Icons.view_agenda_outlined
                            : Icons.grid_view_outlined,
                      ),
                    ),
                    PopupMenuButton<SortOption>(
                      tooltip: 'Sort photos',
                      icon: const Icon(Icons.sort),
                      initialValue: ctrl.sortOption,
                      onSelected: ctrl.setSortOption,
                      itemBuilder: (_) => [
                        for (final opt in SortOption.values)
                          PopupMenuItem(
                            value: opt,
                            child: Row(
                              children: [
                                Icon(
                                  opt.icon,
                                  size: 18,
                                  color: opt == ctrl.sortOption
                                      ? tokens.accent
                                      : tokens.mutedText,
                                ),
                                const SizedBox(width: 10),
                                Text(opt.label),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),

        // Limited-access banner on Android 14+ / iOS 14+
        if (ctrl.galleryAccess == GalleryAccessState.limited)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Material(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 17, color: tokens.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Showing selected photos only.',
                        style: context.textStyles.bodySmall?.copyWith(
                          color: context.colors.onSurface,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: ctrl.openAppSettings,
                      child: const Text('Allow all'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Search bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchController,
            onChanged: ctrl.setSearchQuery,
            decoration: InputDecoration(
              hintText: 'Search by time, place, album, app, tag, or filename...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: ctrl.searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        ctrl.setSearchQuery('');
                      },
                      icon: const Icon(Icons.close, size: 18),
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Contextual active filter chips from Places / Organize
        if (ctrl.selectedApp != null ||
            ctrl.selectedAlbum != null ||
            ctrl.selectedLocationKey != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (ctrl.selectedAlbum != null)
                    InputChip(
                      avatar: const Icon(Icons.photo_album_outlined, size: 15),
                      label: Text('Album: ${ctrl.selectedAlbum}'),
                      onDeleted: () => ctrl.setAlbumFilter(null),
                    ),
                  if (ctrl.selectedApp != null)
                    InputChip(
                      avatar: const Icon(Icons.apps, size: 15),
                      label: Text('App: ${ctrl.selectedApp}'),
                      onDeleted: () => ctrl.setAppFilter(null),
                    ),
                  if (ctrl.selectedLocationKey != null)
                    InputChip(
                      avatar: const Icon(Icons.location_on_outlined, size: 15),
                      label: Text(ctrl.selectedLocationKey!),
                      onDeleted: () => ctrl.setLocationFilter(null),
                    ),
                ],
              ),
            ),
          ),

        // Horizontal quick filter chips
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _QuickChip(
                label: 'All Photos',
                selected: ctrl.quickFilter == QuickFilter.all &&
                    ctrl.selectedCategory == null,
                onTap: () {
                  ctrl.setQuickFilter(QuickFilter.all);
                  ctrl.setCategoryFilter(null);
                },
              ),
              const SizedBox(width: 8),
              _QuickChip(
                label: 'Screenshots (${ctrl.totalScreenshots})',
                icon: Icons.screenshot_outlined,
                selected: ctrl.quickFilter == QuickFilter.screenshots,
                onTap: () => ctrl.setQuickFilter(
                  ctrl.quickFilter == QuickFilter.screenshots
                      ? QuickFilter.all
                      : QuickFilter.screenshots,
                ),
              ),
              const SizedBox(width: 8),
              _QuickChip(
                label: 'With GPS (${ctrl.totalWithGps})',
                icon: Icons.location_on_outlined,
                selected: ctrl.quickFilter == QuickFilter.withGps,
                onTap: () => ctrl.setQuickFilter(
                  ctrl.quickFilter == QuickFilter.withGps
                      ? QuickFilter.all
                      : QuickFilter.withGps,
                ),
              ),
              const SizedBox(width: 8),
              _QuickChip(
                label: 'No Location (${ctrl.totalMissingLocation})',
                icon: Icons.location_off_outlined,
                selected: ctrl.quickFilter == QuickFilter.missingLocation,
                onTap: () => ctrl.setQuickFilter(
                  ctrl.quickFilter == QuickFilter.missingLocation
                      ? QuickFilter.all
                      : QuickFilter.missingLocation,
                ),
              ),
              const SizedBox(width: 8),
              _QuickChip(
                label: 'Favorites',
                icon: Icons.star_outline_rounded,
                selected: ctrl.quickFilter == QuickFilter.favorites,
                onTap: () => ctrl.setQuickFilter(
                  ctrl.quickFilter == QuickFilter.favorites
                      ? QuickFilter.all
                      : QuickFilter.favorites,
                ),
              ),
              const SizedBox(width: 8),
              for (final cat in ScreenshotCategory.values) ...[
                _QuickChip(
                  label: cat.label,
                  icon: cat.icon,
                  selected: ctrl.selectedCategory == cat,
                  onTap: () => ctrl.setCategoryFilter(
                    ctrl.selectedCategory == cat ? null : cat,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Content area
        Expanded(
          child: items.isEmpty
              ? _EmptyState(
                  permissionDenied:
                      ctrl.galleryAccess == GalleryAccessState.denied,
                  hasFilters: hasActiveFilter,
                  onAllowAccess: ctrl.requestGalleryAccessAndLoad,
                  onOpenSettings: ctrl.openAppSettings,
                  onClearFilters: () {
                    _searchController.clear();
                    ctrl.clearFilters();
                  },
                  onLoadSamples: ctrl.loadSamples,
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final crossAxisCount = w >= 1200
                        ? 5
                        : w >= 900
                            ? 4
                            : w >= 600
                                ? 3
                                : 2;

                    return RefreshIndicator(
                      onRefresh: ctrl.refreshGallery,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          for (final entry in groups.entries) ...[
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                              sliver: SliverToBoxAdapter(
                                child: Row(
                                  children: [
                                    Text(
                                      entry.key,
                                      style: context.textStyles.titleSmall
                                          ?.copyWith(color: tokens.mutedText),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: tokens.mutedSurface,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${entry.value.length}',
                                        style: context.textStyles.labelSmall
                                            ?.copyWith(color: tokens.mutedText),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (ctrl.isGridView)
                              SliverPadding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                sliver: SliverGrid(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: 0.72,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = entry.value[index];
                                      final selected =
                                          ctrl.selectedIds.contains(item.id);
                                      return ScreenshotGridCard(
                                        item: item,
                                        smartFilename:
                                            ctrl.template.generateFilename(item),
                                        isSelected: selected,
                                        selectionMode: ctrl.isSelectionMode,
                                        onTap: () => ctrl.isSelectionMode
                                            ? ctrl.toggleSelection(item.id)
                                            : _openDetail(item),
                                        onLongPress: () =>
                                            ctrl.toggleSelection(item.id),
                                      );
                                    },
                                    childCount: entry.value.length,
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                sliver: SliverList.separated(
                                  itemCount: entry.value.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final item = entry.value[index];
                                    final selected =
                                        ctrl.selectedIds.contains(item.id);
                                    return ScreenshotListTile(
                                      item: item,
                                      smartFilename:
                                          ctrl.template.generateFilename(item),
                                      isSelected: selected,
                                      selectionMode: ctrl.isSelectionMode,
                                      onTap: () => ctrl.isSelectionMode
                                          ? ctrl.toggleSelection(item.id)
                                          : _openDetail(item),
                                      onLongPress: () =>
                                          ctrl.toggleSelection(item.id),
                                    );
                                  },
                                ),
                              ),
                          ],
                          if (ctrl.hasMoreGallery)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                              sliver: SliverToBoxAdapter(
                                child: Center(
                                  child: OutlinedButton.icon(
                                    onPressed: ctrl.isLoadingMore
                                        ? null
                                        : ctrl.loadMoreFromGallery,
                                    icon: ctrl.isLoadingMore
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.expand_more),
                                    label: Text(
                                      ctrl.isLoadingMore
                                          ? 'Loading more...'
                                          : 'Load more photos (${ctrl.totalDevicePhotos - ctrl.allItems.length} remaining)',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SliverToBoxAdapter(child: SizedBox(height: 40)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = context.colors;

    return FilterChip(
      selected: selected,
      showCheckmark: false,
      avatar: icon != null
          ? Icon(
              icon,
              size: 15,
              color: selected ? colors.onPrimary : tokens.mutedText,
            )
          : null,
      label: Text(label),
      onSelected: (_) => onTap(),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onClear,
    required this.onSelectAll,
    required this.onMove,
    required this.onExportJson,
    required this.onDelete,
  });

  final int count;
  final VoidCallback onClear;
  final VoidCallback onSelectAll;
  final VoidCallback onMove;
  final VoidCallback onExportJson;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.tokens.accentSoft,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Exit selection',
            onPressed: onClear,
            icon: const Icon(Icons.close),
          ),
          Text('$count selected', style: context.textStyles.titleSmall),
          const Spacer(),
          IconButton(
            tooltip: 'Select all',
            onPressed: onSelectAll,
            icon: const Icon(Icons.select_all),
          ),
          IconButton(
            tooltip: 'Move to category',
            onPressed: onMove,
            icon: const Icon(Icons.drive_file_move_outlined),
          ),
          IconButton(
            tooltip: 'Copy JSON',
            onPressed: onExportJson,
            icon: const Icon(Icons.data_object),
          ),
          IconButton(
            tooltip: 'Remove selected',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline, color: context.tokens.danger),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.permissionDenied,
    required this.hasFilters,
    required this.onAllowAccess,
    required this.onOpenSettings,
    required this.onClearFilters,
    required this.onLoadSamples,
  });

  final bool permissionDenied;
  final bool hasFilters;
  final VoidCallback onAllowAccess;
  final VoidCallback onOpenSettings;
  final VoidCallback onClearFilters;
  final VoidCallback onLoadSamples;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: tokens.mutedSurface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  permissionDenied
                      ? Icons.lock_outline_rounded
                      : hasFilters
                          ? Icons.search_off_outlined
                          : Icons.photo_library_outlined,
                  size: 32,
                  color: permissionDenied ? tokens.accent : tokens.mutedText,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                permissionDenied
                    ? 'Allow Gallery Access'
                    : hasFilters
                        ? 'No matching photos'
                        : 'No photos found yet',
                style: context.textStyles.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                permissionDenied
                    ? 'Grant photo and media location permissions so the app can automatically show your photos & screenshots with their time, place, and metadata.'
                    : hasFilters
                        ? 'Try a different keyword or clear the active filters.'
                        : 'Photos and screenshots on your device will appear here automatically.',
                style: context.textStyles.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              if (permissionDenied)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: onAllowAccess,
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Allow access'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenSettings,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: const Text('Open settings'),
                    ),
                    TextButton(
                      onPressed: onLoadSamples,
                      child: const Text('Preview with sample items'),
                    ),
                  ],
                )
              else if (hasFilters)
                FilledButton.icon(
                  onPressed: onClearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: const Text('Clear filters'),
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: onAllowAccess,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Scan gallery'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onLoadSamples,
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: const Text('Load samples'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

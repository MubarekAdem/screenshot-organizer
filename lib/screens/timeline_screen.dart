import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/screenshot_cards.dart';
import 'detail_screen.dart';

/// Main chronological screenshot organizer view with search, filters, sorting, and bulk actions.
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
          SnackBar(content: Text('Moved screenshots to ${picked.label}')),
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
        ctrl.selectedLocationKey != null;

    if (_searchController.text != ctrl.searchQuery) {
      _searchController.value = TextEditingValue(
        text: ctrl.searchQuery,
        selection: TextSelection.collapsed(offset: ctrl.searchQuery.length),
      );
    }

    // Group items while preserving sort order when sorted by date.
    final Map<String, List<ScreenshotItem>> groups = {};
    if (ctrl.sortOption == SortOption.newest || ctrl.sortOption == SortOption.oldest) {
      for (final item in items) {
        final key = _groupLabel(item.takenAt);
        groups.putIfAbsent(key, () => []).add(item);
      }
    } else {
      groups['Sorted by ${ctrl.sortOption.label}'] = items;
    }

    return Column(
      children: [
        // Top header / bulk selection bar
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
                        SnackBar(content: Text('Deleted $count screenshot(s)')),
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
                          Text('Screenshots', style: context.textStyles.headlineSmall),
                          Text(
                            '${ctrl.allItems.length} organized · ${ctrl.totalWithGps} with GPS',
                            style: context.textStyles.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: ctrl.isGridView ? 'Switch to list view' : 'Switch to grid view',
                      onPressed: ctrl.toggleViewMode,
                      icon: Icon(
                        ctrl.isGridView ? Icons.view_agenda_outlined : Icons.grid_view_outlined,
                      ),
                    ),
                    PopupMenuButton<SortOption>(
                      tooltip: 'Sort screenshots',
                      icon: const Icon(Icons.sort),
                      initialValue: ctrl.sortOption,
                      onSelected: ctrl.setSortOption,
                      itemBuilder: (_) => [
                        for (final opt in SortOption.values)
                          PopupMenuItem(
                            value: opt,
                            child: Row(
                              children: [
                                Icon(opt.icon, size: 18, color: opt == ctrl.sortOption ? tokens.accent : tokens.mutedText),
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

        // Search input
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchController,
            onChanged: ctrl.setSearchQuery,
            decoration: InputDecoration(
              hintText: 'Search by time, place, app, tag, or filename...',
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

        // Active contextual filter badges (from Places or Organize tabs)
        if (ctrl.selectedApp != null || ctrl.selectedLocationKey != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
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

        // Horizontal filter chips
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _QuickChip(
                label: 'All',
                selected: ctrl.quickFilter == QuickFilter.all && ctrl.selectedCategory == null,
                onTap: () {
                  ctrl.setQuickFilter(QuickFilter.all);
                  ctrl.setCategoryFilter(null);
                },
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

        // Main grouped content
        Expanded(
          child: items.isEmpty
              ? _EmptyState(
                  hasFilters: hasActiveFilter,
                  onClearFilters: () {
                    _searchController.clear();
                    ctrl.clearFilters();
                  },
                  onImport: ctrl.importFromDevice,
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

                    return CustomScrollView(
                      slivers: [
                        for (final entry in groups.entries) ...[
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                            sliver: SliverToBoxAdapter(
                              child: Row(
                                children: [
                                  Text(
                                    entry.key,
                                    style: context.textStyles.titleSmall?.copyWith(
                                      color: tokens.mutedText,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: tokens.mutedSurface,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${entry.value.length}',
                                      style: context.textStyles.labelSmall?.copyWith(
                                        color: tokens.mutedText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (ctrl.isGridView)
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              sliver: SliverGrid(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 0.72,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final item = entry.value[index];
                                    final selected = ctrl.selectedIds.contains(item.id);
                                    return ScreenshotGridCard(
                                      item: item,
                                      smartFilename: ctrl.template.generateFilename(item),
                                      isSelected: selected,
                                      selectionMode: ctrl.isSelectionMode,
                                      onTap: () => ctrl.isSelectionMode
                                          ? ctrl.toggleSelection(item.id)
                                          : _openDetail(item),
                                      onLongPress: () => ctrl.toggleSelection(item.id),
                                    );
                                  },
                                  childCount: entry.value.length,
                                ),
                              ),
                            )
                          else
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              sliver: SliverList.separated(
                                itemCount: entry.value.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final item = entry.value[index];
                                  final selected = ctrl.selectedIds.contains(item.id);
                                  return ScreenshotListTile(
                                    item: item,
                                    smartFilename: ctrl.template.generateFilename(item),
                                    isSelected: selected,
                                    selectionMode: ctrl.isSelectionMode,
                                    onTap: () => ctrl.isSelectionMode
                                        ? ctrl.toggleSelection(item.id)
                                        : _openDetail(item),
                                    onLongPress: () => ctrl.toggleSelection(item.id),
                                  );
                                },
                              ),
                            ),
                        ],
                        const SliverToBoxAdapter(child: SizedBox(height: 92)),
                      ],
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
          Text(
            '$count selected',
            style: context.textStyles.titleSmall,
          ),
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
            tooltip: 'Delete selected',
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
    required this.hasFilters,
    required this.onClearFilters,
    required this.onImport,
    required this.onLoadSamples,
  });

  final bool hasFilters;
  final VoidCallback onClearFilters;
  final VoidCallback onImport;
  final VoidCallback onLoadSamples;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: tokens.mutedSurface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  hasFilters ? Icons.search_off_outlined : Icons.photo_library_outlined,
                  size: 30,
                  color: tokens.mutedText,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                hasFilters ? 'No matching screenshots' : 'Your organizer is empty',
                style: context.textStyles.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                hasFilters
                    ? 'Try a different keyword or clear the active filters to view everything.'
                    : 'Import screenshots from your device to extract timestamps, GPS coordinates, app names, and device specs.',
                style: context.textStyles.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              if (hasFilters)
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
                      onPressed: onImport,
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                      label: const Text('Import screenshots'),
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

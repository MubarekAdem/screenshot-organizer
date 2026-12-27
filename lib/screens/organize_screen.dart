import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/screenshot_artwork.dart';

/// Smart organizer hub: coverage metrics, folders (album / app / category / device),
/// and customizable metadata filename template builder.
class OrganizeScreen extends StatelessWidget {
  const OrganizeScreen({
    super.key,
    required this.controller,
    required this.onOpenCategory,
    required this.onOpenApp,
    required this.onOpenAlbum,
  });

  final OrganizerController controller;
  final ValueChanged<ScreenshotCategory> onOpenCategory;
  final ValueChanged<String> onOpenApp;
  final ValueChanged<String> onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tpl = controller.template;
    final sampleItem = controller.allItems.isNotEmpty ? controller.allItems.first : null;
    final catCounts = controller.categoryCounts;
    final deviceCounts = controller.deviceCounts;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Organize', style: context.textStyles.headlineSmall),
              const SizedBox(height: 2),
              Text(
                'Smart folders, metadata coverage & standardized naming rules',
                style: context.textStyles.bodySmall,
              ),
              const SizedBox(height: 16),

              // Summary metrics grid
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 640 ? 4 : 2;
                  final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _MetricTile(
                        width: cardWidth,
                        label: 'Total',
                        value: '${controller.allItems.length}',
                        icon: Icons.photo_library_outlined,
                      ),
                      _MetricTile(
                        width: cardWidth,
                        label: 'Geotagged',
                        value: '${controller.totalWithGps}',
                        icon: Icons.location_on_outlined,
                        accent: true,
                      ),
                      _MetricTile(
                        width: cardWidth,
                        label: 'Favorites',
                        value: '${controller.totalFavorites}',
                        icon: Icons.star_outline_rounded,
                      ),
                      _MetricTile(
                        width: cardWidth,
                        label: 'Storage',
                        value: controller.formattedTotalStorage,
                        icon: Icons.storage_outlined,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // Smart Filename Template Builder
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.drive_file_rename_outline, size: 19, color: tokens.accent),
                          const SizedBox(width: 8),
                          Text('Smart Metadata Naming Rule', style: context.textStyles.titleMedium),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Every screenshot gets a sortable metadata name from the tokens you choose.',
                        style: context.textStyles.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilterChip(
                            label: const Text('Date'),
                            selected: tpl.includeDate,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeDate: v)),
                          ),
                          FilterChip(
                            label: const Text('Time'),
                            selected: tpl.includeTime,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeTime: v)),
                          ),
                          FilterChip(
                            label: const Text('Location'),
                            selected: tpl.includeLocation,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeLocation: v)),
                          ),
                          FilterChip(
                            label: const Text('App'),
                            selected: tpl.includeApp,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeApp: v)),
                          ),
                          FilterChip(
                            label: const Text('Device'),
                            selected: tpl.includeDevice,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeDevice: v)),
                          ),
                          FilterChip(
                            label: const Text('Category'),
                            selected: tpl.includeCategory,
                            onSelected: (v) => controller.updateTemplate(tpl.copyWith(includeCategory: v)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text('Separator:', style: context.textStyles.bodySmall),
                          const SizedBox(width: 10),
                          for (final sep in ['_', '-', '.']) ...[
                            ChoiceChip(
                              label: Text(sep == '_' ? 'Underscore _' : sep == '-' ? 'Dash -' : 'Dot .'),
                              selected: tpl.separator == sep,
                              onSelected: (_) => controller.updateTemplate(tpl.copyWith(separator: sep)),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.mutedSurface,
                          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                          border: Border.all(color: tokens.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pattern: ${tpl.patternPreview}',
                              style: monoStyle(context, fontSize: 11, color: tokens.mutedText),
                            ),
                            if (sampleItem != null) ...[
                              const SizedBox(height: 5),
                              SelectableText(
                                tpl.generateFilename(sampleItem),
                                style: monoStyle(
                                  context,
                                  fontSize: 12.5,
                                  color: tokens.accent,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Device Albums
              if (controller.albumCounts.isNotEmpty) ...[
                Text('Device Albums', style: context.textStyles.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in controller.albumCounts.entries)
                      ActionChip(
                        avatar: const Icon(Icons.photo_album_outlined, size: 16),
                        label: Text('${entry.key} (${entry.value})'),
                        onPressed: () => onOpenAlbum(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
              ],

              // Categories
              Text('Categories', style: context.textStyles.titleMedium),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 780
                      ? 3
                      : constraints.maxWidth >= 500
                          ? 2
                          : 1;
                  final tileW = (constraints.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final cat in ScreenshotCategory.values)
                        SizedBox(
                          width: tileW,
                          child: Material(
                            color: context.colors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                              side: BorderSide(color: tokens.cardBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => onOpenCategory(cat),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: cat.tint.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(cat.icon, size: 19, color: cat.tint),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(cat.label, style: context.textStyles.titleSmall),
                                    ),
                                    Text(
                                      '${catCounts[cat] ?? 0}',
                                      style: context.textStyles.titleSmall?.copyWith(
                                        color: tokens.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),

              // Smart App Folders (auto-created from Samsung / Xiaomi / Huawei / OPPO / Vivo / Tecno / Pixel filenames)
              Text('App Folders', style: context.textStyles.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Auto-grouped from Samsung, Xiaomi, Huawei, OPPO, Vivo, Tecno & Pixel screenshot names',
                style: context.textStyles.bodySmall,
              ),
              const SizedBox(height: 10),
              if (controller.groupedByApp.isEmpty)
                Text('No app folders detected yet.', style: context.textStyles.bodySmall)
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 780
                        ? 4
                        : constraints.maxWidth >= 480
                            ? 3
                            : 2;
                    final tileW = (constraints.maxWidth - (cols - 1) * 10) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final entry in controller.groupedByApp.entries)
                          SizedBox(
                            width: tileW,
                            child: _AppFolderCard(
                              appName: entry.key,
                              items: entry.value,
                              onTap: () => onOpenApp(entry.key),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 22),

              // Detected Phone Naming Patterns
              if (controller.namingPatternCounts.isNotEmpty) ...[
                Text('Detected Phone Formats', style: context.textStyles.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in controller.namingPatternCounts.entries)
                      Chip(
                        avatar: Icon(Icons.smartphone_outlined, size: 15, color: tokens.accent),
                        label: Text('${entry.key} (${entry.value})'),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
              ],

              // By Device
              Text('By Capture Device', style: context.textStyles.titleMedium),
              const SizedBox(height: 10),
              Card(
                child: deviceCounts.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('No device info yet.', style: context.textStyles.bodySmall),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < deviceCounts.length; i++) ...[
                            Builder(builder: (context) {
                              final entry = deviceCounts.entries.elementAt(i);
                              return ListTile(
                                leading: Icon(Icons.devices_outlined, color: tokens.accent),
                                title: Text(entry.key),
                                trailing: Text(
                                  '${entry.value} screenshot${entry.value == 1 ? '' : 's'}',
                                  style: context.textStyles.bodySmall,
                                ),
                              );
                            }),
                            if (i < deviceCounts.length - 1) const Divider(),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppFolderCard extends StatelessWidget {
  const _AppFolderCard({
    required this.appName,
    required this.items,
    required this.onTap,
  });

  final String appName;
  final List<ScreenshotItem> items;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final cover = items.first;

    return Material(
      color: context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        side: BorderSide(color: tokens.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ScreenshotArtwork(item: cover),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${items.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Row(
                children: [
                  Icon(Icons.folder_rounded, size: 16, color: tokens.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      appName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.titleSmall?.copyWith(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = false,
  });

  final double width;
  final String label;
  final String value;
  final IconData icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: accent ? tokens.accent : tokens.mutedText),
              const SizedBox(height: 8),
              Text(value, style: context.textStyles.titleLarge),
              const SizedBox(height: 2),
              Text(label, style: context.textStyles.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

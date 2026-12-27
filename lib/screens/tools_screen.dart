import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';

/// Utilities screen for appearance settings, JSON export, batch rename scripts, and library actions.
class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key, required this.controller});

  final OrganizerController controller;

  void _showExportDialog(BuildContext context, {required String title, required String content}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 560,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 380),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ctx.tokens.mutedSurface,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(color: ctx.tokens.cardBorder),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: monoStyle(ctx, fontSize: 11.5),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: content));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Copied $title to clipboard')),
              );
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tools', style: context.textStyles.headlineSmall),
              const SizedBox(height: 2),
              Text(
                'Export metadata, generate rename scripts & customize appearance',
                style: context.textStyles.bodySmall,
              ),
              const SizedBox(height: 18),

              // Appearance card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.contrast, size: 19, color: tokens.accent),
                          const SizedBox(width: 8),
                          Text('Appearance', style: context.textStyles.titleMedium),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto_outlined, size: 18),
                              label: Text('System'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode_outlined, size: 18),
                              label: Text('Light'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode_outlined, size: 18),
                              label: Text('Dark'),
                            ),
                          ],
                          selected: {controller.themeMode},
                          onSelectionChanged: (set) => controller.setThemeMode(set.first),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Export & Rename tools
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.data_object, color: tokens.accent),
                      title: const Text('Export Metadata Catalog (JSON)'),
                      subtitle: Text(
                        'Includes timestamps, GPS, device info, smart names, tags & raw EXIF',
                        style: context.textStyles.bodySmall,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showExportDialog(
                        context,
                        title: 'Metadata JSON Catalog',
                        content: controller.exportCatalogJson(),
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(Icons.terminal, color: tokens.accent),
                      title: const Text('Generate Batch Rename Script'),
                      subtitle: Text(
                        'Shell commands using template: ${controller.template.patternPreview}',
                        style: context.textStyles.bodySmall,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showExportDialog(
                        context,
                        title: 'Batch Rename Script',
                        content: controller.generateRenameScript(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Library management
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.add_photo_alternate_outlined, color: tokens.accent),
                      title: const Text('Import Real Screenshots / Photos'),
                      subtitle: Text(
                        'Parse EXIF GPS, dates, camera/device tags & filename patterns',
                        style: context.textStyles.bodySmall,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final count = await controller.importFromDevice();
                        if (context.mounted && count > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Imported $count screenshot(s)')),
                          );
                        }
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(Icons.auto_awesome_outlined, color: tokens.mutedText),
                      title: const Text('Restore Sample Screenshots'),
                      subtitle: Text(
                        'Re-adds any deleted demo items so you can explore all features',
                        style: context.textStyles.bodySmall,
                      ),
                      onTap: () async {
                        await controller.loadSamples();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Sample screenshots restored')),
                          );
                        }
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(Icons.delete_sweep_outlined, color: tokens.danger),
                      title: Text(
                        'Clear Library',
                        style: TextStyle(color: tokens.danger),
                      ),
                      subtitle: Text(
                        'Removes all saved entries from this device',
                        style: context.textStyles.bodySmall,
                      ),
                      onTap: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Clear all screenshots?'),
                            content: const Text(
                              'This removes all metadata entries stored inside the organizer app.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: ctx.tokens.danger,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) {
                          await controller.clearAll();
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Screenshot Organizer runs 100% locally — metadata parsing and EXIF inspection never upload your images anywhere.',
                style: context.textStyles.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

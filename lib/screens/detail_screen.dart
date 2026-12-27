import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/screenshot_artwork.dart';

/// Full metadata inspector & editor for a single screenshot.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.controller,
    required this.itemId,
  });

  final OrganizerController controller;
  final String itemId;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  bool _showRawMetadata = false;
  String? _loadedNotesId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.ensureEnriched(widget.itemId);
    });
  }

  @override
  void dispose() {
    _notesController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _copy(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _editTitleAndLocation(ScreenshotItem item) async {
    final titleCtrl = TextEditingController(text: item.displayTitle);
    final placeCtrl = TextEditingController(text: item.location?.placeName ?? '');
    final cityCtrl = TextEditingController(text: item.location?.city ?? '');
    final countryCtrl = TextEditingController(text: item.location?.country ?? '');
    final latCtrl = TextEditingController(
      text: item.location?.latitude?.toStringAsFixed(5) ?? '',
    );
    final lngCtrl = TextEditingController(
      text: item.location?.longitude?.toStringAsFixed(5) ?? '',
    );
    final appCtrl = TextEditingController(text: item.sourceApp ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Metadata'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Display title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: appCtrl,
                  decoration: const InputDecoration(labelText: 'Source app (e.g. Chrome, Maps)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: placeCtrl,
                  decoration: const InputDecoration(labelText: 'Place / landmark name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cityCtrl,
                        decoration: const InputDecoration(labelText: 'City'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 96,
                      child: TextField(
                        controller: countryCtrl,
                        decoration: const InputDecoration(labelText: 'Country'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        decoration: const InputDecoration(labelText: 'Latitude'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        decoration: const InputDecoration(labelText: 'Longitude'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final place = placeCtrl.text.trim();
      final city = cityCtrl.text.trim();
      final country = countryCtrl.text.trim();
      final lat = double.tryParse(latCtrl.text.trim());
      final lng = double.tryParse(lngCtrl.text.trim());
      final hasAnyLocation = place.isNotEmpty || city.isNotEmpty || (lat != null && lng != null);

      final updatedLocation = hasAnyLocation
          ? GeoLocation(
              placeName: place.isNotEmpty ? place : (city.isNotEmpty ? city : ''),
              city: city.isNotEmpty ? city : null,
              country: country.isNotEmpty ? country : null,
              latitude: lat,
              longitude: lng,
              altitudeMeters: item.location?.altitudeMeters,
              isManual: true,
            )
          : null;

      await widget.controller.updateItem(
        item.copyWith(
          displayTitle: titleCtrl.text.trim().isEmpty
              ? item.displayTitle
              : titleCtrl.text.trim(),
          sourceApp: appCtrl.text.trim().isEmpty ? null : appCtrl.text.trim(),
          location: updatedLocation,
          clearLocation: !hasAnyLocation,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Metadata saved')),
        );
      }
    }

    titleCtrl.dispose();
    placeCtrl.dispose();
    cityCtrl.dispose();
    countryCtrl.dispose();
    latCtrl.dispose();
    lngCtrl.dispose();
    appCtrl.dispose();
  }

  Future<void> _confirmDelete(ScreenshotItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete screenshot?'),
        content: Text('Remove "${item.displayTitle}" from your organizer library?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.deleteItem(item.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final item = widget.controller.getById(widget.itemId);
        if (item == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Details')),
            body: const Center(child: Text('Screenshot not found')),
          );
        }

        if (_loadedNotesId != item.id) {
          _notesController.text = item.notes;
          _loadedNotesId = item.id;
        }

        final tokens = context.tokens;
        final smartName = widget.controller.template.generateFilename(item);
        final jsonStr = const JsonEncoder.withIndent('  ')
            .convert(item.toJson(template: widget.controller.template));
        final isWide = MediaQuery.sizeOf(context).width >= 860;

        final previewWidget = Container(
          decoration: BoxDecoration(
            color: tokens.mutedSurface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: tokens.cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          constraints: BoxConstraints(
            maxHeight: isWide ? 620 : 340,
            minHeight: 240,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Hero(
                    tag: 'screenshot_${item.id}',
                    child: ScreenshotArtwork(
                      item: item,
                      fit: BoxFit.contain,
                      highRes: true,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${item.format} · ${item.width}×${item.height}',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        );

        final metadataColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Title + quick chips
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.displayTitle, style: context.textStyles.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        '${item.sourceApp ?? "Unknown app"} · ${item.deviceLabel}',
                        style: context.textStyles.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  tooltip: item.isFavorite ? 'Remove favorite' : 'Favorite',
                  onPressed: () => widget.controller.toggleFavorite(item.id),
                  icon: Icon(
                    item.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: item.isFavorite ? const Color(0xFFF59E0B) : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Standardized metadata filename card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.drive_file_rename_outline, size: 17, color: tokens.accent),
                        const SizedBox(width: 6),
                        Text('Metadata Filename', style: context.textStyles.titleSmall),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => _copy(smartName, 'Copied metadata filename'),
                          icon: const Icon(Icons.copy, size: 15),
                          label: const Text('Copy'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tokens.mutedSurface,
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        border: Border.all(color: tokens.cardBorder),
                      ),
                      child: SelectableText(
                        smartName,
                        style: monoStyle(context, fontSize: 12.5, color: tokens.accent, weight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Original: ${item.originalFilename}',
                      style: monoStyle(context, fontSize: 11, color: tokens.mutedText),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Quick action row
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _editTitleAndLocation(item),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit info & GPS'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _copy(jsonStr, 'Copied JSON metadata'),
                  icon: const Icon(Icons.data_object, size: 17),
                  label: const Text('Copy JSON'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _confirmDelete(item),
                  style: OutlinedButton.styleFrom(foregroundColor: tokens.danger),
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: const Text('Delete'),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // When taken
            _SectionCard(
              title: 'When Taken',
              icon: Icons.schedule,
              rows: [
                _InfoRow('Date', DateFormat('EEEE, MMMM d, yyyy').format(item.takenAt)),
                _InfoRow('Exact time', '${DateFormat('HH:mm:ss').format(item.takenAt)} (${item.timezoneLabel ?? "Local"})'),
                _InfoRow('Source', item.timestampSource.label),
              ],
            ),
            const SizedBox(height: 12),

            // Where taken
            _SectionCard(
              title: 'Where Taken',
              icon: Icons.location_on_outlined,
              trailing: TextButton(
                onPressed: () => _editTitleAndLocation(item),
                child: Text(item.hasLocation ? 'Edit' : 'Add place'),
              ),
              rows: item.hasLocation
                  ? [
                      _InfoRow('Place', item.location!.displayLabel),
                      _InfoRow(
                        'Coordinates',
                        item.location!.decimalString,
                        mono: true,
                      ),
                      if (item.location!.hasCoordinates)
                        _InfoRow('DMS', item.location!.dmsString, mono: true),
                      if (item.location!.altitudeMeters != null)
                        _InfoRow(
                          'Elevation',
                          '${item.location!.altitudeMeters!.round()} m',
                        ),
                      _InfoRow(
                        'Origin',
                        item.location!.isManual ? 'Manually entered' : 'Embedded EXIF GPS',
                      ),
                    ]
                  : [
                      const _InfoRow(
                        'Location',
                        'No GPS or place attached to this screenshot.',
                      ),
                    ],
            ),
            const SizedBox(height: 12),

            // Device & File specs
            _SectionCard(
              title: 'Device & File Specs',
              icon: Icons.devices_outlined,
              rows: [
                _InfoRow('Device', item.deviceLabel),
                if (item.namingPattern != null && item.namingPattern!.isNotEmpty)
                  _InfoRow('Naming format', item.namingPattern!),
                if (item.albumName != null && item.albumName!.isNotEmpty)
                  _InfoRow('Album', item.albumName!),
                if (item.relativePath != null && item.relativePath!.isNotEmpty)
                  _InfoRow('Folder', item.relativePath!, mono: true),
                if (item.software != null) _InfoRow('OS / Software', item.software!),
                _InfoRow('Source app', item.sourceApp ?? 'Not detected'),
                if (item.sourceUrl != null && item.sourceUrl!.isNotEmpty)
                  _InfoRow('Captured from', item.sourceUrl!, mono: true),
                _InfoRow(
                  'Resolution',
                  item.width > 0 && item.height > 0
                      ? '${item.resolutionLabel} (${item.aspectRatioLabel} · ${((item.width * item.height) / 1000000).toStringAsFixed(1)} MP)'
                      : 'Unknown',
                ),
                _InfoRow('File size', '${item.formattedSize} (${item.format})'),
                if (item.colorSpace != null) _InfoRow('Color profile', item.colorSpace!),
                if (item.orientation != null) _InfoRow('Orientation', item.orientation!),
              ],
            ),
            const SizedBox(height: 12),

            // Category, tags, notes
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.folder_outlined, size: 17, color: tokens.accent),
                        const SizedBox(width: 6),
                        Text('Organize', style: context.textStyles.titleSmall),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('Category', style: context.textStyles.bodySmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final cat in ScreenshotCategory.values)
                          ChoiceChip(
                            label: Text(cat.label),
                            avatar: Icon(
                              cat.icon,
                              size: 15,
                              color: item.category == cat
                                  ? context.colors.onPrimary
                                  : tokens.mutedText,
                            ),
                            selected: item.category == cat,
                            onSelected: (_) {
                              widget.controller.updateItem(item.copyWith(category: cat));
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Tags', style: context.textStyles.bodySmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in item.tags)
                          InputChip(
                            label: Text('#$tag'),
                            onDeleted: () {
                              widget.controller.updateItem(
                                item.copyWith(
                                  tags: item.tags.where((t) => t != tag).toList(),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tagController,
                            decoration: const InputDecoration(
                              hintText: 'Add tag (e.g. urgent, tax)',
                              isDense: true,
                            ),
                            onSubmitted: (val) => _addTag(item, val),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: () => _addTag(item, _tagController.text),
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Notes', style: context.textStyles.bodySmall),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _notesController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Write context about this screenshot...',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          widget.controller.updateItem(
                            item.copyWith(notes: _notesController.text.trim()),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Notes saved')),
                          );
                        },
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save notes'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Raw EXIF / File tags table
            Card(
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    onTap: () => setState(() => _showRawMetadata = !_showRawMetadata),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.table_chart_outlined, size: 17, color: tokens.accent),
                          const SizedBox(width: 6),
                          Text(
                            'Raw Metadata Tags (${item.rawMetadata.length})',
                            style: context.textStyles.titleSmall,
                          ),
                          const Spacer(),
                          Icon(_showRawMetadata ? Icons.expand_less : Icons.expand_more),
                        ],
                      ),
                    ),
                  ),
                  if (_showRawMetadata) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: item.rawMetadata.entries.map((e) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 150,
                                  child: Text(
                                    e.key,
                                    style: monoStyle(context, fontSize: 11, color: tokens.mutedText),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: SelectableText(
                                    e.value,
                                    style: monoStyle(context, fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Screenshot Metadata'),
            actions: [
              IconButton(
                tooltip: 'Edit metadata',
                onPressed: () => _editTitleAndLocation(item),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Copy smart name',
                onPressed: () => _copy(smartName, 'Copied metadata filename'),
                icon: const Icon(Icons.copy_outlined),
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: previewWidget),
                            const SizedBox(width: 24),
                            Expanded(flex: 6, child: metadataColumn),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            previewWidget,
                            const SizedBox(height: 16),
                            metadataColumn,
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _addTag(ScreenshotItem item, String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(' ', '-');
    if (cleaned.isEmpty) return;
    _tagController.clear();
    if (item.tags.contains(cleaned)) return;
    widget.controller.updateItem(item.copyWith(tags: [...item.tags, cleaned]));
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.rows,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final List<_InfoRow> rows;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: context.tokens.accent),
                const SizedBox(width: 6),
                Text(title, style: context.textStyles.titleSmall),
                const Spacer(),
                ?trailing,
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++) ...[
              rows[i],
              if (i < rows.length - 1) const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: context.textStyles.bodySmall?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SelectableText(
            value,
            style: mono
                ? monoStyle(context, fontSize: 12)
                : context.textStyles.bodyMedium?.copyWith(fontSize: 13.5),
          ),
        ),
      ],
    );
  }
}

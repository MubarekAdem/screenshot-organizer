import 'package:material_ui/material_ui.dart';

import '../services/organizer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/metadata_map_canvas.dart';
import '../widgets/screenshot_artwork.dart';

/// Groups screenshots by where they were taken, with an interactive coordinate canvas.
class PlacesScreen extends StatefulWidget {
  const PlacesScreen({
    super.key,
    required this.controller,
    required this.onOpenLocationInTimeline,
  });

  final OrganizerController controller;
  final ValueChanged<String> onOpenLocationInTimeline;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  String? _highlightedKey;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final tokens = context.tokens;
    final groups = ctrl.groupedByLocation;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Places', style: context.textStyles.headlineSmall),
              const SizedBox(height: 2),
              Text(
                'Browse screenshots grouped by embedded GPS & place tags',
                style: context.textStyles.bodySmall,
              ),
              const SizedBox(height: 16),

              MetadataMapCanvas(
                locationGroups: groups,
                selectedLocationKey: _highlightedKey,
                onSelectLocation: (key) {
                  setState(() => _highlightedKey = key);
                },
              ),
              const SizedBox(height: 16),

              if (groups.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'Import screenshots to see location clusters here.',
                        style: context.textStyles.bodySmall,
                      ),
                    ),
                  ),
                )
              else ...[
                for (final entry in groups.entries) ...[
                  Builder(
                    builder: (context) {
                      final items = entry.value;
                      final isMissing = entry.key == OrganizerController.noLocationKey;
                      final firstGeo = items.first.location;
                      final isHighlighted = _highlightedKey == entry.key;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: context.colors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                            side: BorderSide(
                              color: isHighlighted ? tokens.accent : tokens.cardBorder,
                              width: isHighlighted ? 1.8 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => widget.onOpenLocationInTimeline(entry.key),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                                    child: SizedBox(
                                      width: 58,
                                      height: 58,
                                      child: ScreenshotArtwork(item: items.first),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              isMissing
                                                  ? Icons.location_off_outlined
                                                  : Icons.location_on_outlined,
                                              size: 16,
                                              color: isMissing ? tokens.warning : tokens.accent,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                entry.key,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.textStyles.titleSmall,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          isMissing
                                              ? 'Tap to view & assign locations manually'
                                              : (firstGeo?.hasCoordinates ?? false)
                                                  ? firstGeo!.decimalString
                                                  : 'Manual place label',
                                          style: isMissing
                                              ? context.textStyles.bodySmall
                                              : monoStyle(
                                                  context,
                                                  fontSize: 11.5,
                                                  color: tokens.mutedText,
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.mutedSurface,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${items.length}',
                                      style: context.textStyles.labelMedium,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.chevron_right, color: tokens.mutedText),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

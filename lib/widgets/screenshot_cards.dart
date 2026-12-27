import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../theme/app_theme.dart';
import 'screenshot_artwork.dart';

/// Compact gallery card displaying thumbnail, time/location overlays, and metadata summary.
class ScreenshotGridCard extends StatelessWidget {
  const ScreenshotGridCard({
    super.key,
    required this.item,
    required this.smartFilename,
    required this.isSelected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
  });

  final ScreenshotItem item;
  final String smartFilename;
  final bool isSelected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = context.colors;
    final timeLabel = DateFormat('HH:mm').format(item.takenAt);
    final dateLabel = DateFormat('MMM d').format(item.takenAt);

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${item.displayTitle}, taken $dateLabel at $timeLabel, '
          '${item.location?.shortLabel ?? "no location"}',
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          side: BorderSide(
            color: isSelected ? tokens.accent : tokens.cardBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail area with subtle metadata pills
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'screenshot_${item.id}',
                      child: ScreenshotArtwork(item: item),
                    ),
                    // Top-left time badge
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _OverlayPill(
                        icon: Icons.schedule,
                        label: timeLabel,
                      ),
                    ),
                    // Top-right selection checkbox or favorite indicator
                    if (selectionMode || item.isFavorite)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: selectionMode
                            ? Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? tokens.accent
                                      : Colors.black.withValues(alpha: 0.55),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                ),
                                child: isSelected
                                    ? const Icon(Icons.check, size: 15, color: Colors.white)
                                    : null,
                              )
                            : Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.58),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.star_rounded, size: 15, color: Color(0xFFFBBF24)),
                              ),
                      ),
                    // Bottom-left GPS/Location pill
                    Positioned(
                      bottom: 8,
                      left: 8,
                      right: 8,
                      child: Row(
                        children: [
                          Flexible(
                            child: _OverlayPill(
                              icon: item.hasGps
                                  ? Icons.location_on
                                  : Icons.location_off_outlined,
                              label: item.location?.shortLabel ?? 'No GPS',
                              highlight: item.hasGps,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Clean metadata footer
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.titleSmall?.copyWith(fontSize: 13.5),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(item.category.icon, size: 12.5, color: tokens.accent),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${item.sourceApp ?? item.category.label} · $dateLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.bodySmall?.copyWith(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      smartFilename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(
                        context,
                        fontSize: 10,
                        color: tokens.mutedText,
                      ),
                    ),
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

/// Detailed horizontal metadata row for List view mode.
class ScreenshotListTile extends StatelessWidget {
  const ScreenshotListTile({
    super.key,
    required this.item,
    required this.smartFilename,
    required this.isSelected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
  });

  final ScreenshotItem item;
  final String smartFilename;
  final bool isSelected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = context.colors;
    final timestamp = DateFormat('MMM d, yyyy · HH:mm').format(item.takenAt);

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        side: BorderSide(
          color: isSelected ? tokens.accent : tokens.cardBorder,
          width: isSelected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                child: SizedBox(
                  width: 68,
                  height: 82,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: 'screenshot_${item.id}',
                        child: ScreenshotArtwork(item: item),
                      ),
                      if (selectionMode)
                        Container(
                          color: isSelected
                              ? tokens.accent.withValues(alpha: 0.35)
                              : Colors.black.withValues(alpha: 0.25),
                          alignment: Alignment.center,
                          child: Icon(
                            isSelected ? Icons.check_circle : Icons.circle_outlined,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.titleSmall,
                          ),
                        ),
                        if (item.isFavorite)
                          const Icon(Icons.star_rounded, size: 16, color: Color(0xFFFBBF24)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      smartFilename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(context, fontSize: 10.5, color: tokens.accent),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _InlineMeta(icon: Icons.schedule, text: timestamp),
                        _InlineMeta(
                          icon: item.hasGps
                              ? Icons.location_on_outlined
                              : Icons.location_off_outlined,
                          text: item.location?.shortLabel ?? 'No GPS',
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _MetaTag(label: item.category.label),
                        _MetaTag(label: '${item.width}×${item.height}'),
                        _MetaTag(label: item.formattedSize),
                      ],
                    ),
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

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: highlight
            ? const Color(0xFF0F766E).withValues(alpha: 0.9)
            : Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: Colors.white),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineMeta extends StatelessWidget {
  const _InlineMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final muted = context.tokens.mutedText;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: muted),
        const SizedBox(width: 3),
        Text(text, style: context.textStyles.bodySmall?.copyWith(fontSize: 11.5)),
      ],
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.tokens.mutedSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: context.textStyles.labelSmall?.copyWith(
          color: context.tokens.mutedText,
          fontSize: 10.5,
        ),
      ),
    );
  }
}

import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../models/screenshot_item.dart';
import '../theme/app_theme.dart';

/// Offline minimalist coordinate map plotting geotagged screenshot clusters.
class MetadataMapCanvas extends StatelessWidget {
  const MetadataMapCanvas({
    super.key,
    required this.locationGroups,
    required this.selectedLocationKey,
    required this.onSelectLocation,
  });

  final Map<String, List<ScreenshotItem>> locationGroups;
  final String? selectedLocationKey;
  final ValueChanged<String> onSelectLocation;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final geoPins = <_MapPin>[];

    for (final entry in locationGroups.entries) {
      final geoItem = entry.value.cast<ScreenshotItem?>().firstWhere(
            (i) => i != null && i.hasGps,
            orElse: () => null,
          );
      if (geoItem == null || geoItem.location == null) continue;
      geoPins.add(
        _MapPin(
          key: entry.key,
          label: geoItem.location!.city ?? entry.key,
          lat: geoItem.location!.latitude!,
          lng: geoItem.location!.longitude!,
          count: entry.value.length,
        ),
      );
    }

    if (geoPins.isEmpty) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: tokens.mutedSurface,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: tokens.cardBorder),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.public_off_outlined, size: 32, color: tokens.mutedText),
            const SizedBox(height: 8),
            Text('No GPS coordinates yet', style: context.textStyles.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Import geotagged images or add coordinates in any screenshot.',
              style: context.textStyles.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    double minLat = geoPins.map((p) => p.lat).reduce(math.min);
    double maxLat = geoPins.map((p) => p.lat).reduce(math.max);
    double minLng = geoPins.map((p) => p.lng).reduce(math.min);
    double maxLng = geoPins.map((p) => p.lng).reduce(math.max);

    final latSpan = math.max(maxLat - minLat, 0.08);
    final lngSpan = math.max(maxLng - minLng, 0.08);
    minLat -= latSpan * 0.22;
    maxLat += latSpan * 0.22;
    minLng -= lngSpan * 0.22;
    maxLng += lngSpan * 0.22;

    return Container(
      height: 230,
      decoration: BoxDecoration(
        color: context.isDarkMode ? const Color(0xFF101820) : const Color(0xFFEAF2F1),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: tokens.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          return Stack(
            children: [
              CustomPaint(
                size: Size(w, h),
                painter: _GridMapPainter(isDark: context.isDarkMode),
              ),
              Positioned(
                top: 10,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: tokens.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.my_location, size: 12, color: tokens.accent),
                      const SizedBox(width: 5),
                      Text(
                        '${geoPins.length} geotagged place${geoPins.length == 1 ? '' : 's'}',
                        style: context.textStyles.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
              // Coordinate bounds legend
              Positioned(
                bottom: 8,
                right: 10,
                child: Text(
                  '${((minLat + maxLat) / 2).toStringAsFixed(2)}°, ${((minLng + maxLng) / 2).toStringAsFixed(2)}°',
                  style: monoStyle(context, fontSize: 10, color: tokens.mutedText),
                ),
              ),
              // Interactive pin markers
              for (final pin in geoPins) ...[
                Builder(
                  builder: (context) {
                    final nx = ((pin.lng - minLng) / (maxLng - minLng)).clamp(0.10, 0.90);
                    final ny = (1.0 - (pin.lat - minLat) / (maxLat - minLat)).clamp(0.18, 0.82);
                    final isActive = selectedLocationKey == pin.key;

                    return Positioned(
                      left: nx * w - 22,
                      top: ny * h - 22,
                      child: Tooltip(
                        message: '${pin.key} (${pin.count})',
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => onSelectLocation(pin.key),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: EdgeInsets.symmetric(
                                  horizontal: isActive ? 10 : 8,
                                  vertical: isActive ? 6 : 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isActive ? tokens.accent : context.colors.primary,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: isActive ? 2.2 : 1.5,
                                  ),
                                ),
                                child: Text(
                                  '${pin.count}',
                                  style: TextStyle(
                                    color: isActive
                                        ? tokens.onAccent
                                        : context.colors.onPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _MapPin {
  const _MapPin({
    required this.key,
    required this.label,
    required this.lat,
    required this.lng,
    required this.count,
  });

  final String key;
  final String label;
  final double lat;
  final double lng;
  final int count;
}

class _GridMapPainter extends CustomPainter {
  _GridMapPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF0F766E)).withValues(alpha: 0.08)
      ..strokeWidth = 1;

    const step = 34.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Subtle topographic rings
    final ringPaint = Paint()
      ..color = (isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E)).withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * 0.62, size.height * 0.42), width: 150, height: 95),
      ringPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * 0.62, size.height * 0.42), width: 220, height: 140),
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GridMapPainter oldDelegate) => oldDelegate.isDark != isDark;
}

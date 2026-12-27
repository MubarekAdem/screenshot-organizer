import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import '../models/screenshot_item.dart';

/// Simple bounded in-memory cache for fast gallery thumbnail scrolling.
class _ThumbnailCache {
  static const int _maxEntries = 180;
  static final Map<String, Uint8List> _thumbs = {};

  static Uint8List? get(String key) => _thumbs[key];

  static void put(String key, Uint8List bytes) {
    if (_thumbs.length >= _maxEntries) {
      _thumbs.remove(_thumbs.keys.first);
    }
    _thumbs[key] = bytes;
  }
}

/// Renders real gallery assets (`photo_manager`), imported file bytes, or
/// offline custom-painted mockup artwork for sample items.
class ScreenshotArtwork extends StatelessWidget {
  const ScreenshotArtwork({
    super.key,
    required this.item,
    this.fit = BoxFit.cover,
    this.highRes = false,
  });

  final ScreenshotItem item;
  final BoxFit fit;
  final bool highRes;

  @override
  Widget build(BuildContext context) {
    if (item.imageBytes != null && item.imageBytes!.isNotEmpty) {
      return Image.memory(
        item.imageBytes!,
        fit: fit,
        gaplessPlayback: true,
        semanticLabel: item.displayTitle,
      );
    }

    if (item.asset != null) {
      return _AssetImage(
        asset: item.asset!,
        semanticLabel: item.displayTitle,
        fit: fit,
        highRes: highRes,
      );
    }

    return Semantics(
      image: true,
      label: '${item.displayTitle} screenshot preview',
      child: CustomPaint(
        painter: _SampleMockupPainter(
          kind: item.sampleKind ?? item.category.slug,
          accent: item.category.tint,
          isDark: Theme.of(context).brightness == Brightness.dark,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _AssetImage extends StatefulWidget {
  const _AssetImage({
    required this.asset,
    required this.semanticLabel,
    required this.fit,
    required this.highRes,
  });

  final AssetEntity asset;
  final String semanticLabel;
  final BoxFit fit;
  final bool highRes;

  @override
  State<_AssetImage> createState() => _AssetImageState();
}

class _AssetImageState extends State<_AssetImage> {
  Uint8List? _bytes;
  bool _failed = false;

  String get _cacheKey => '${widget.asset.id}_${widget.highRes ? "hi" : "th"}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _AssetImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset.id != widget.asset.id ||
        oldWidget.highRes != widget.highRes) {
      _bytes = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final cached = _ThumbnailCache.get(_cacheKey);
    if (cached != null) {
      if (mounted) setState(() => _bytes = cached);
      return;
    }

    try {
      Uint8List? data;
      if (widget.highRes) {
        data = await widget.asset.thumbnailDataWithSize(
          const ThumbnailSize(1600, 1600),
          quality: 92,
        );
        data ??= await widget.asset.originBytes;
      } else {
        data = await widget.asset.thumbnailDataWithSize(
          const ThumbnailSize.square(420),
          quality: 82,
        );
      }

      if (!mounted) return;
      if (data != null && data.isNotEmpty) {
        _ThumbnailCache.put(_cacheKey, data);
        setState(() => _bytes = data);
      } else {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        gaplessPlayback: true,
        semanticLabel: widget.semanticLabel,
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? const Color(0xFF1C1C20) : const Color(0xFFF0F0F3),
      alignment: Alignment.center,
      child: _failed
          ? Icon(
              Icons.broken_image_outlined,
              size: 24,
              color: isDark ? const Color(0xFF71717A) : const Color(0xFFA1A1AA),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _SampleMockupPainter extends CustomPainter {
  _SampleMockupPainter({
    required this.kind,
    required this.accent,
    required this.isDark,
  });

  final String kind;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bg = switch (kind) {
      'code' => const Color(0xFF0F172A),
      'map' => isDark ? const Color(0xFF17202A) : const Color(0xFFEBF3F2),
      'social' => const Color(0xFF1C1917),
      _ => isDark ? const Color(0xFF1A1A1F) : const Color(0xFFF6F6F8),
    };
    final card = switch (kind) {
      'code' => const Color(0xFF1E293B),
      'social' => const Color(0xFF292524),
      _ => isDark ? const Color(0xFF24242B) : Colors.white,
    };
    final ink = (kind == 'code' || kind == 'social' || isDark)
        ? const Color(0xFFE4E4E7)
        : const Color(0xFF27272A);
    final muted = (kind == 'code' || kind == 'social' || isDark)
        ? const Color(0xFF71717A)
        : const Color(0xFFA1A1AA);

    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final barPaint = Paint()..color = muted.withValues(alpha: 0.45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.045, w * 0.16, h * 0.018), const Radius.circular(4)),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.78, h * 0.045, w * 0.14, h * 0.018), const Radius.circular(4)),
      barPaint,
    );

    switch (kind) {
      case 'receipt':
        _drawReceipt(canvas, size, card, ink, muted);
      case 'map':
        _drawMap(canvas, size, card, ink, muted);
      case 'ticket':
        _drawTicket(canvas, size, card, ink, muted);
      case 'code':
        _drawCode(canvas, size, card, ink, muted);
      case 'chat':
        _drawChat(canvas, size, card, ink, muted);
      case 'design':
        _drawDesign(canvas, size, card, ink, muted);
      case 'shopping':
        _drawShopping(canvas, size, card, ink, muted);
      case 'social':
        _drawSocial(canvas, size);
      default:
        _drawGeneric(canvas, size, card, muted);
    }
  }

  void _drawReceipt(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.14, w * 0.76, h * 0.74), const Radius.circular(10)),
      Paint()..color = card,
    );
    canvas.drawCircle(Offset(w * 0.5, h * 0.24), w * 0.075, Paint()..color = accent.withValues(alpha: 0.16));
    canvas.drawCircle(Offset(w * 0.5, h * 0.24), w * 0.032, Paint()..color = accent);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.28, h * 0.36, w * 0.44, h * 0.042), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.85),
    );
    final dash = Paint()
      ..color = muted.withValues(alpha: 0.4)
      ..strokeWidth = 1.2;
    for (double x = w * 0.19; x < w * 0.81; x += w * 0.065) {
      canvas.drawLine(Offset(x, h * 0.46), Offset(x + w * 0.035, h * 0.46), dash);
    }
    for (var i = 0; i < 4; i++) {
      final y = h * (0.53 + i * 0.075);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.2, y, w * (i == 3 ? 0.32 : 0.38), h * 0.022), const Radius.circular(3)),
        Paint()..color = muted.withValues(alpha: i == 3 ? 0.7 : 0.45),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.65, y, w * 0.15, h * 0.022), const Radius.circular(3)),
        Paint()..color = (i == 3 ? accent : ink).withValues(alpha: 0.75),
      );
    }
  }

  void _drawMap(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    final road = Paint()
      ..color = isDark ? const Color(0xFF283545) : Colors.white
      ..strokeWidth = w * 0.055
      ..strokeCap = StrokeCap.round;
    final minor = Paint()
      ..color = (isDark ? const Color(0xFF22303E) : Colors.white).withValues(alpha: 0.75)
      ..strokeWidth = w * 0.022;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.06, h * 0.15, w * 0.34, h * 0.22), const Radius.circular(8)),
      Paint()..color = const Color(0xFF0F766E).withValues(alpha: isDark ? 0.24 : 0.15),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.56, h * 0.44, w * 0.38, h * 0.22), const Radius.circular(8)),
      Paint()..color = const Color(0xFF2563EB).withValues(alpha: isDark ? 0.20 : 0.12),
    );
    canvas.drawLine(Offset(0, h * 0.35), Offset(w, h * 0.58), road);
    canvas.drawLine(Offset(w * 0.2, 0), Offset(w * 0.78, h), road);
    canvas.drawLine(Offset(w * 0.12, h * 0.72), Offset(w * 0.92, h * 0.22), minor);
    canvas.drawLine(Offset(w * 0.52, 0), Offset(w * 0.45, h), minor);
    final route = Path()
      ..moveTo(w * 0.26, h * 0.62)
      ..quadraticBezierTo(w * 0.48, h * 0.54, w * 0.54, h * 0.38);
    canvas.drawPath(
      route,
      Paint()
        ..color = const Color(0xFF2563EB)
        ..strokeWidth = 3.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(w * 0.54, h * 0.38), w * 0.09, Paint()..color = accent.withValues(alpha: 0.2));
    canvas.drawCircle(Offset(w * 0.54, h * 0.38), w * 0.042, Paint()..color = accent);
    canvas.drawCircle(Offset(w * 0.54, h * 0.38), w * 0.018, Paint()..color = Colors.white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.71, w * 0.84, h * 0.2), const Radius.circular(10)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.15, h * 0.76, w * 0.5, h * 0.028), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.85),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.15, h * 0.82, w * 0.34, h * 0.02), const Radius.circular(3)),
      Paint()..color = muted.withValues(alpha: 0.65),
    );
  }

  void _drawTicket(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.15, w * 0.76, h * 0.16), const Radius.circular(10)),
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.27, w * 0.76, h * 0.58), const Radius.circular(10)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.2, h * 0.36, w * 0.18, h * 0.055), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.9),
    );
    canvas.drawLine(
      Offset(w * 0.42, h * 0.388),
      Offset(w * 0.58, h * 0.388),
      Paint()..color = muted..strokeWidth = 1.8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.62, h * 0.36, w * 0.18, h * 0.055), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.9),
    );
    final bar = Paint()..color = ink.withValues(alpha: 0.85);
    var x = w * 0.2;
    var i = 0;
    while (x < w * 0.79) {
      final bw = (i % 3 == 0) ? 3.2 : 1.6;
      canvas.drawRect(Rect.fromLTWH(x, h * 0.58, bw, h * 0.19), bar);
      x += bw + (i % 2 == 0 ? 3.4 : 2.1);
      i++;
    }
  }

  void _drawCode(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.13, w * 0.84, h * 0.75), const Radius.circular(10)),
      Paint()..color = card,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(w * (0.14 + i * 0.055), h * 0.2),
        w * 0.016,
        Paint()..color = [const Color(0xFFEF4444), const Color(0xFFF59E0B), const Color(0xFF22C55E)][i],
      );
    }
    final widths = [0.46, 0.62, 0.38, 0.58, 0.5, 0.3, 0.54];
    final colors = [
      const Color(0xFF38BDF8),
      const Color(0xFFA78BFA),
      const Color(0xFF4ADE80),
      const Color(0xFFE2E8F0),
      const Color(0xFFFB923C),
      const Color(0xFF38BDF8),
      const Color(0xFF94A3B8),
    ];
    for (var i = 0; i < widths.length; i++) {
      final indent = (i == 0 || i == 6) ? 0.14 : (i == 2 || i == 4 ? 0.26 : 0.2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * indent, h * (0.29 + i * 0.075), w * widths[i] * 0.78, h * 0.026),
          const Radius.circular(3),
        ),
        Paint()..color = colors[i].withValues(alpha: 0.88),
      );
    }
  }

  void _drawChat(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    final bubbles = [
      (0.08, 0.16, 0.58, 0.12, false),
      (0.32, 0.32, 0.60, 0.11, true),
      (0.08, 0.48, 0.64, 0.14, false),
      (0.38, 0.67, 0.54, 0.11, true),
    ];
    for (final (left, top, bw, bh, outgoing) in bubbles) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * left, h * top, w * bw, h * bh), const Radius.circular(10)),
        Paint()..color = outgoing ? accent.withValues(alpha: isDark ? 0.45 : 0.18) : card,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * (left + 0.06), h * (top + 0.035), w * (bw - 0.18), h * 0.022), const Radius.circular(3)),
        Paint()..color = ink.withValues(alpha: 0.65),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * (left + 0.06), h * (top + 0.072), w * (bw - 0.30), h * 0.018), const Radius.circular(3)),
        Paint()..color = muted.withValues(alpha: 0.65),
      );
    }
  }

  void _drawDesign(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    final swatches = [
      const Color(0xFF18181B),
      const Color(0xFF0F766E),
      const Color(0xFF2DD4BF),
      const Color(0xFFE4E4E7),
    ];
    for (var i = 0; i < swatches.length; i++) {
      final col = i % 2;
      final row = i ~/ 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * (0.1 + col * 0.42), h * (0.15 + row * 0.24), w * 0.38, h * 0.2), const Radius.circular(10)),
        Paint()..color = swatches[i],
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.1, h * 0.68, w * 0.8, h * 0.19), const Radius.circular(10)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.74, w * 0.42, h * 0.028), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.8),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.8, w * 0.62, h * 0.02), const Radius.circular(3)),
      Paint()..color = muted.withValues(alpha: 0.6),
    );
  }

  void _drawShopping(Canvas canvas, Size size, Color card, Color ink, Color muted) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.14, w * 0.76, h * 0.42), const Radius.circular(10)),
      Paint()..color = accent.withValues(alpha: 0.14),
    );
    final center = Offset(w * 0.5, h * 0.35);
    canvas.drawCircle(center, w * 0.16, Paint()..color = const Color(0xFF18181B));
    canvas.drawCircle(center, w * 0.10, Paint()..color = const Color(0xFF3F3F46));
    canvas.drawCircle(center, w * 0.055, Paint()..color = accent.withValues(alpha: 0.7));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.62, w * 0.55, h * 0.036), const Radius.circular(4)),
      Paint()..color = ink.withValues(alpha: 0.85),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.68, w * 0.32, h * 0.028), const Radius.circular(4)),
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.76, w * 0.76, h * 0.10), const Radius.circular(8)),
      Paint()..color = ink,
    );
  }

  void _drawSocial(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sky = Rect.fromLTWH(w * 0.08, h * 0.14, w * 0.84, h * 0.64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(sky, const Radius.circular(12)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF312E81), Color(0xFFBE185D), Color(0xFFF59E0B)],
        ).createShader(sky),
    );
    canvas.drawCircle(Offset(w * 0.5, h * 0.50), w * 0.11, Paint()..color = const Color(0xFFFEF3C7).withValues(alpha: 0.92));
    final hill = Path()
      ..moveTo(w * 0.08, h * 0.78)
      ..lineTo(w * 0.08, h * 0.62)
      ..quadraticBezierTo(w * 0.3, h * 0.50, w * 0.56, h * 0.63)
      ..quadraticBezierTo(w * 0.76, h * 0.54, w * 0.92, h * 0.60)
      ..lineTo(w * 0.92, h * 0.78)
      ..close();
    canvas.drawPath(hill, Paint()..color = const Color(0xFF1C1917));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.82, w * 0.48, h * 0.028), const Radius.circular(4)),
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
  }

  void _drawGeneric(Canvas canvas, Size size, Color card, Color muted) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.16, w * 0.76, h * 0.68), const Radius.circular(10)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.2, h * 0.28, w * 0.6, h * 0.04), const Radius.circular(4)),
      Paint()..color = muted.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _SampleMockupPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.accent != accent ||
        oldDelegate.isDark != isDark;
  }
}

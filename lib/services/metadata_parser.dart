import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:exif/exif.dart';
import '../models/screenshot_item.dart';

/// Parses real EXIF tags, image headers, and smart screenshot filename patterns.
abstract final class MetadataParser {
  static Future<ScreenshotItem> fromBytes({
    required Uint8List bytes,
    required String filename,
    DateTime? fallbackModified,
  }) async {
    final ext = _extractExtension(filename);
    final format = _detectFormat(bytes, ext);
    final rawMap = <String, String>{};

    // 1. Extract EXIF tags if present (JPEG, TIFF, HEIC-in-some-cases, WebP-exif).
    Map<String, IfdTag> exifTags = const {};
    try {
      exifTags = await readExifFromBytes(bytes);
      for (final entry in exifTags.entries) {
        final printed = entry.value.printable.trim();
        if (printed.isNotEmpty) {
          rawMap[entry.key] = printed;
        }
      }
    } catch (_) {
      // Non-EXIF images (most PNG screenshots) simply skip EXIF extraction.
    }

    // 2. Decode pixel dimensions using fast header parsing, with codec fallback.
    final dims = _parseHeaderDimensions(bytes) ?? await _decodeDimensions(bytes);
    final width = dims?.$1 ?? 0;
    final height = dims?.$2 ?? 0;

    // 3. Parse smart metadata directly from screenshot filename conventions.
    final filenameInfo = parseFilename(filename);

    // 4. Resolve capture timestamp priority: EXIF Original > Digitized > DateTime > Filename > Fallback.
    final exifOrig = _parseExifDate(exifTags['EXIF DateTimeOriginal']?.printable);
    final exifDig = _parseExifDate(exifTags['EXIF DateTimeDigitized']?.printable);
    final exifBasic = _parseExifDate(exifTags['Image DateTime']?.printable);

    final DateTime takenAt;
    final TimestampSource source;
    if (exifOrig != null) {
      takenAt = exifOrig;
      source = TimestampSource.exifOriginal;
    } else if (exifDig != null) {
      takenAt = exifDig;
      source = TimestampSource.exifDigitized;
    } else if (exifBasic != null) {
      takenAt = exifBasic;
      source = TimestampSource.exifDateTime;
    } else if (filenameInfo.dateTime != null) {
      takenAt = filenameInfo.dateTime!;
      source = TimestampSource.filename;
    } else {
      takenAt = fallbackModified ?? DateTime.now();
      source = TimestampSource.fileModified;
    }

    // 5. Extract GPS coordinates if embedded in EXIF.
    final location = _extractGps(exifTags);

    // 6. Device & capture properties.
    final make = exifTags['Image Make']?.printable.trim();
    final model = exifTags['Image Model']?.printable.trim();
    final software = exifTags['Image Software']?.printable.trim();
    final orientation = exifTags['Image Orientation']?.printable.trim();
    final colorSpace = exifTags['EXIF ColorSpace']?.printable.trim();

    final sourceApp = filenameInfo.app ?? _inferAppFromSoftware(software);
    final inferredModel = (model != null && model.isNotEmpty)
        ? model
        : filenameInfo.deviceHint;
    final category = classifyCategory(
      filename: filename,
      sourceApp: sourceApp,
      hasGps: location?.hasCoordinates ?? false,
    );

    final displayTitle = _buildDisplayTitle(
      filename: filename,
      sourceApp: sourceApp,
      category: category,
    );

    // Add derived file metadata to the raw inspector table.
    rawMap.putIfAbsent('File.OriginalName', () => filename);
    rawMap.putIfAbsent('File.Format', () => format);
    rawMap.putIfAbsent('File.SizeBytes', () => bytes.length.toString());
    if (width > 0 && height > 0) {
      rawMap.putIfAbsent('Image.Width', () => '$width px');
      rawMap.putIfAbsent('Image.Height', () => '$height px');
    }
    rawMap.putIfAbsent('Parser.TimestampSource', () => source.label);
    if (sourceApp != null) {
      rawMap.putIfAbsent('Parser.DetectedApp', () => sourceApp);
    }

    return ScreenshotItem(
      id: 'imp_${DateTime.now().microsecondsSinceEpoch}_${filename.hashCode.abs()}',
      originalFilename: filename,
      displayTitle: displayTitle,
      takenAt: takenAt,
      timestampSource: source,
      fileSizeBytes: bytes.length,
      format: format,
      fileExtension: ext.isEmpty ? format.toLowerCase() : ext,
      width: width,
      height: height,
      category: category,
      location: location,
      sourceApp: sourceApp,
      deviceMake: (make != null && make.isNotEmpty) ? make : null,
      deviceModel: inferredModel,
      software: (software != null && software.isNotEmpty) ? software : null,
      colorSpace: (colorSpace != null && colorSpace.isNotEmpty) ? colorSpace : 'sRGB',
      orientation: (orientation != null && orientation.isNotEmpty) ? orientation : 'Normal',
      timezoneLabel: _formatTimezone(takenAt),
      tags: _autoTags(sourceApp, category, location != null),
      isSample: false,
      rawMetadata: rawMap,
      imageBytes: bytes,
    );
  }

  /// Extracts timestamp, source app, and OS/device hint from common screenshot filenames.
  static ParsedFilenameInfo parseFilename(String filename) {
    final base = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;

    DateTime? dt;
    String? deviceHint;

    // Pattern 1: Android -> Screenshot_20261226-234012_Chrome or Screenshot_2026-12-26-23-40-12
    final androidCompact = RegExp(
      r'(?:Screenshot|IMG|VID)[_\-\s]?(\d{4})(\d{2})(\d{2})[_\-\s](\d{2})(\d{2})(\d{2})',
      caseSensitive: false,
    ).firstMatch(base);
    if (androidCompact != null) {
      dt = _safeDate(
        int.parse(androidCompact.group(1)!),
        int.parse(androidCompact.group(2)!),
        int.parse(androidCompact.group(3)!),
        int.parse(androidCompact.group(4)!),
        int.parse(androidCompact.group(5)!),
        int.parse(androidCompact.group(6)!),
      );
      if (base.toLowerCase().startsWith('screenshot_')) {
        deviceHint = 'Android Screenshot';
      }
    }

    // Pattern 2: macOS / Windows -> Screenshot 2026-12-26 at 11.40.12 PM / 2026-12-26 234012
    if (dt == null) {
      final macPattern = RegExp(
        r'(\d{4})[\-_.](\d{2})[\-_.](\d{2})(?:\s+at\s+|\s+|T|[_\-])(\d{1,2})[\-_.:](\d{2})(?:[\-_.:](\d{2}))?(?:\s*([AP]M))?',
        caseSensitive: false,
      ).firstMatch(base);
      if (macPattern != null) {
        var hour = int.parse(macPattern.group(4)!);
        final minute = int.parse(macPattern.group(5)!);
        final second = macPattern.group(6) != null ? int.parse(macPattern.group(6)!) : 0;
        final ampm = macPattern.group(7)?.toUpperCase();
        if (ampm == 'PM' && hour < 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;
        dt = _safeDate(
          int.parse(macPattern.group(1)!),
          int.parse(macPattern.group(2)!),
          int.parse(macPattern.group(3)!),
          hour,
          minute,
          second,
        );
        if (base.toLowerCase().contains('screen shot') ||
            base.toLowerCase().contains(' at ')) {
          deviceHint = 'macOS / Desktop';
        }
      }
    }

    // Pattern 3: Date only -> 2026-12-26
    if (dt == null) {
      final dateOnly = RegExp(r'(\d{4})[\-_](\d{2})[\-_](\d{2})').firstMatch(base);
      if (dateOnly != null) {
        dt = _safeDate(
          int.parse(dateOnly.group(1)!),
          int.parse(dateOnly.group(2)!),
          int.parse(dateOnly.group(3)!),
          12,
          0,
          0,
        );
      }
    }

    // Detect known source app keywords in filename.
    final lower = base.toLowerCase();
    String? app;
    const appKeywords = <String, String>{
      'whatsapp': 'WhatsApp',
      'telegram': 'Telegram',
      'chrome': 'Chrome',
      'safari': 'Safari',
      'firefox': 'Firefox',
      'instagram': 'Instagram',
      'tiktok': 'TikTok',
      'youtube': 'YouTube',
      'maps': 'Google Maps',
      'googlemaps': 'Google Maps',
      'slack': 'Slack',
      'discord': 'Discord',
      'vscode': 'VS Code',
      'github': 'GitHub',
      'figma': 'Figma',
      'twitter': 'X / Twitter',
      'amazon': 'Amazon',
      'uber': 'Uber',
      'booking': 'Booking',
      'telebirr': 'telebirr',
      'cbe': 'CBE Birr',
      'gmail': 'Gmail',
      'notes': 'Notes',
      'terminal': 'Terminal',
    };
    for (final entry in appKeywords.entries) {
      if (lower.contains(entry.key)) {
        app = entry.value;
        break;
      }
    }

    // Android appends the app name after the second underscore: Screenshot_YYYYMMDD-HHMMSS_AppName
    if (app == null) {
      final suffixMatch = RegExp(
        r'Screenshot[_\-]\d{8}[_\-]\d{6}[_\-]([A-Za-z][A-Za-z0-9 ]+)',
        caseSensitive: false,
      ).firstMatch(base);
      if (suffixMatch != null) {
        final rawApp = suffixMatch.group(1)!.trim();
        if (rawApp.isNotEmpty) app = rawApp;
      }
    }

    return ParsedFilenameInfo(
      dateTime: dt,
      app: app,
      deviceHint: deviceHint,
    );
  }

  static ScreenshotCategory classifyCategory({
    required String filename,
    String? sourceApp,
    bool hasGps = false,
  }) {
    final text = '$filename ${sourceApp ?? ''}'.toLowerCase();
    if (_matchesAny(text, ['receipt', 'invoice', 'payment', 'telebirr', 'cbe', 'bank', 'bill', 'pay'])) {
      return ScreenshotCategory.receipts;
    }
    if (_matchesAny(text, ['ticket', 'flight', 'boarding', 'ethiopian', 'booking', 'hotel', 'pass'])) {
      return ScreenshotCategory.tickets;
    }
    if (_matchesAny(text, ['map', 'location', 'route', 'uber', 'ride', 'feres', 'gps'])) {
      return ScreenshotCategory.maps;
    }
    if (_matchesAny(text, ['whatsapp', 'telegram', 'slack', 'discord', 'chat', 'message', 'sms'])) {
      return ScreenshotCategory.chats;
    }
    if (_matchesAny(text, ['code', 'vscode', 'github', 'terminal', 'error', 'doc', 'flutter', 'api'])) {
      return ScreenshotCategory.code;
    }
    if (_matchesAny(text, ['figma', 'dribbble', 'design', 'palette', 'ui', 'wireframe', 'mockup'])) {
      return ScreenshotCategory.design;
    }
    if (_matchesAny(text, ['shop', 'amazon', 'cart', 'order', 'store', 'product', 'buy'])) {
      return ScreenshotCategory.shopping;
    }
    if (_matchesAny(text, ['instagram', 'tiktok', 'twitter', 'youtube', 'reddit', 'social'])) {
      return ScreenshotCategory.social;
    }
    if (hasGps) return ScreenshotCategory.maps;
    return ScreenshotCategory.unsorted;
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }

  static List<String> _autoTags(String? app, ScreenshotCategory category, bool hasGps) {
    final tags = <String>[];
    if (category != ScreenshotCategory.unsorted) {
      tags.add(category.slug);
    }
    if (app != null && app.isNotEmpty) {
      tags.add(app.toLowerCase().replaceAll(' ', '-'));
    }
    if (hasGps) tags.add('geotagged');
    return tags;
  }

  static String _buildDisplayTitle({
    required String filename,
    String? sourceApp,
    required ScreenshotCategory category,
  }) {
    final base = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;
    final cleaned = base
        .replaceAll(RegExp(r'Screenshot[_\-\s]*\d{8}[_\-]?\d{6}', caseSensitive: false), '')
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .trim();
    if (cleaned.length >= 3) return _titleCase(cleaned);
    if (sourceApp != null) return '$sourceApp ${category.label}';
    return base.replaceAll('_', ' ');
  }

  static String _titleCase(String value) {
    return value
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  static String? _inferAppFromSoftware(String? software) {
    if (software == null || software.isEmpty) return null;
    if (software.toLowerCase().contains('android')) return 'Android System';
    if (software.toLowerCase().contains('ios')) return 'iOS Capture';
    return null;
  }

  static DateTime? _parseExifDate(String? raw) {
    if (raw == null) return null;
    final match = RegExp(r'^(\d{4}):(\d{2}):(\d{2})\s+(\d{2}):(\d{2}):(\d{2})')
        .firstMatch(raw.trim());
    if (match == null) return null;
    return _safeDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
  }

  static DateTime? _safeDate(int y, int m, int d, int hh, int mm, int ss) {
    if (y < 1990 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59 || ss < 0 || ss > 59) return null;
    return DateTime(y, m, d, hh, mm, ss);
  }

  static GeoLocation? _extractGps(Map<String, IfdTag> tags) {
    final latTag = tags['GPS GPSLatitude'];
    final latRef = tags['GPS GPSLatitudeRef']?.printable.trim().toUpperCase();
    final lonTag = tags['GPS GPSLongitude'];
    final lonRef = tags['GPS GPSLongitudeRef']?.printable.trim().toUpperCase();

    final lat = _ratioListToDecimal(latTag, latRef == 'S');
    final lon = _ratioListToDecimal(lonTag, lonRef == 'W');
    if (lat == null || lon == null) return null;

    double? alt;
    final altTag = tags['GPS GPSAltitude'];
    if (altTag != null) {
      final list = altTag.values.toList();
      if (list.isNotEmpty && list.first is Ratio) {
        final r = list.first as Ratio;
        if (r.denominator != 0) alt = r.numerator / r.denominator;
      }
    }

    return GeoLocation(
      placeName: '${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}',
      latitude: lat,
      longitude: lon,
      altitudeMeters: alt,
      isManual: false,
    );
  }

  static double? _ratioListToDecimal(IfdTag? tag, bool negate) {
    if (tag == null) return null;
    final values = tag.values.toList();
    if (values.length < 3) return null;

    double toDouble(dynamic item) {
      if (item is Ratio) {
        return item.denominator == 0 ? 0 : item.numerator / item.denominator;
      }
      if (item is num) return item.toDouble();
      return double.tryParse(item.toString()) ?? 0;
    }

    final deg = toDouble(values[0]);
    final min = toDouble(values[1]);
    final sec = toDouble(values[2]);
    final result = deg + (min / 60.0) + (sec / 3600.0);
    return negate ? -result : result;
  }

  static String _extractExtension(String filename) {
    final dot = filename.lastIndexOf('.');
    if (dot < 0 || dot == filename.length - 1) return 'png';
    return filename.substring(dot + 1).toLowerCase();
  }

  static String _detectFormat(Uint8List bytes, String ext) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'PNG';
    }
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'JPEG';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45) {
      return 'WebP';
    }
    return ext.isEmpty ? 'IMG' : ext.toUpperCase();
  }

  static (int, int)? _parseHeaderDimensions(Uint8List bytes) {
    // PNG IHDR header: bytes 16..23 contain big-endian width & height.
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final data = ByteData.sublistView(bytes);
      return (data.getUint32(16), data.getUint32(20));
    }
    return null;
  }

  static Future<(int, int)?> _decodeDimensions(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final dims = (frame.image.width, frame.image.height);
      frame.image.dispose();
      codec.dispose();
      return dims;
    } catch (_) {
      return null;
    }
  }

  static String _formatTimezone(DateTime dt) {
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final mins = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hours:$mins';
  }
}

class ParsedFilenameInfo {
  const ParsedFilenameInfo({
    this.dateTime,
    this.app,
    this.deviceHint,
  });

  final DateTime? dateTime;
  final String? app;
  final String? deviceHint;
}

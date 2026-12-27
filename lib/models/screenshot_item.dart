import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

/// Categories used to automatically and manually organize screenshots.
enum ScreenshotCategory {
  receipts('Receipts', Icons.receipt_long_outlined, Color(0xFF0F766E)),
  maps('Maps & Places', Icons.map_outlined, Color(0xFF2563EB)),
  chats('Chats', Icons.chat_bubble_outline, Color(0xFF7C3AED)),
  code('Code & Docs', Icons.code_outlined, Color(0xFF0369A1)),
  tickets('Travel & Tickets', Icons.confirmation_number_outlined, Color(0xFFB45309)),
  shopping('Shopping', Icons.shopping_bag_outlined, Color(0xFFBE185D)),
  social('Social', Icons.alternate_email_outlined, Color(0xFF0D9488)),
  design('Design', Icons.palette_outlined, Color(0xFF4F46E5)),
  unsorted('Unsorted', Icons.folder_open_outlined, Color(0xFF52525B));

  const ScreenshotCategory(this.label, this.icon, this.tint);
  final String label;
  final IconData icon;
  final Color tint;

  String get slug => name.toLowerCase();

  static ScreenshotCategory fromName(String? raw) {
    if (raw == null) return ScreenshotCategory.unsorted;
    return ScreenshotCategory.values.firstWhere(
      (c) => c.name == raw || c.label.toLowerCase() == raw.toLowerCase(),
      orElse: () => ScreenshotCategory.unsorted,
    );
  }
}

/// Where the capture timestamp was extracted from.
enum TimestampSource {
  exifOriginal('EXIF DateTimeOriginal'),
  exifDigitized('EXIF DateTimeDigitized'),
  exifDateTime('EXIF DateTime'),
  filename('Filename Pattern'),
  fileModified('File Modified Time'),
  manual('Manual Override');

  const TimestampSource(this.label);
  final String label;

  static TimestampSource fromName(String? raw) {
    return TimestampSource.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => TimestampSource.fileModified,
    );
  }
}

/// Geographic location metadata attached to a screenshot.
class GeoLocation {
  const GeoLocation({
    required this.placeName,
    this.city,
    this.country,
    this.latitude,
    this.longitude,
    this.altitudeMeters,
    this.isManual = false,
  });

  final String placeName;
  final String? city;
  final String? country;
  final double? latitude;
  final double? longitude;
  final double? altitudeMeters;
  final bool isManual;

  bool get hasCoordinates => latitude != null && longitude != null;

  String get displayLabel {
    if (placeName.trim().isNotEmpty) return placeName.trim();
    if (city != null && country != null) return '$city, $country';
    if (city != null) return city!;
    if (hasCoordinates) return decimalString;
    return 'Unknown location';
  }

  String get shortLabel {
    if (city != null && city!.trim().isNotEmpty) return city!.trim();
    if (placeName.trim().isNotEmpty) return placeName.trim();
    if (hasCoordinates) return decimalString;
    return 'No location';
  }

  String get decimalString {
    if (!hasCoordinates) return 'No GPS coordinates';
    return '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)}';
  }

  String get dmsString {
    if (!hasCoordinates) return 'Unavailable';
    return '${_toDms(latitude!, true)}  ${_toDms(longitude!, false)}';
  }

  static String _toDms(double value, bool isLat) {
    final hemi = isLat ? (value >= 0 ? 'N' : 'S') : (value >= 0 ? 'E' : 'W');
    final absVal = value.abs();
    final deg = absVal.floor();
    final minFull = (absVal - deg) * 60;
    final min = minFull.floor();
    final sec = (minFull - min) * 60;
    return '$deg°$min\'${sec.toStringAsFixed(1)}"$hemi';
  }

  GeoLocation copyWith({
    String? placeName,
    String? city,
    String? country,
    double? latitude,
    double? longitude,
    double? altitudeMeters,
    bool? isManual,
    bool clearCoordinates = false,
  }) {
    return GeoLocation(
      placeName: placeName ?? this.placeName,
      city: city ?? this.city,
      country: country ?? this.country,
      latitude: clearCoordinates ? null : (latitude ?? this.latitude),
      longitude: clearCoordinates ? null : (longitude ?? this.longitude),
      altitudeMeters: clearCoordinates ? null : (altitudeMeters ?? this.altitudeMeters),
      isManual: isManual ?? this.isManual,
    );
  }

  Map<String, dynamic> toJson() => {
        'placeName': placeName,
        'city': city,
        'country': country,
        'latitude': latitude,
        'longitude': longitude,
        'altitudeMeters': altitudeMeters,
        'isManual': isManual,
      };

  factory GeoLocation.fromJson(Map<String, dynamic> json) {
    return GeoLocation(
      placeName: (json['placeName'] as String?) ?? '',
      city: json['city'] as String?,
      country: json['country'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      altitudeMeters: (json['altitudeMeters'] as num?)?.toDouble(),
      isManual: (json['isManual'] as bool?) ?? false,
    );
  }
}

/// Controls which metadata tokens appear in standardized screenshot filenames.
class NamingTemplate {
  const NamingTemplate({
    this.includeDate = true,
    this.includeTime = true,
    this.includeLocation = true,
    this.includeApp = true,
    this.includeDevice = false,
    this.includeCategory = true,
    this.separator = '_',
  });

  final bool includeDate;
  final bool includeTime;
  final bool includeLocation;
  final bool includeApp;
  final bool includeDevice;
  final bool includeCategory;
  final String separator;

  NamingTemplate copyWith({
    bool? includeDate,
    bool? includeTime,
    bool? includeLocation,
    bool? includeApp,
    bool? includeDevice,
    bool? includeCategory,
    String? separator,
  }) {
    return NamingTemplate(
      includeDate: includeDate ?? this.includeDate,
      includeTime: includeTime ?? this.includeTime,
      includeLocation: includeLocation ?? this.includeLocation,
      includeApp: includeApp ?? this.includeApp,
      includeDevice: includeDevice ?? this.includeDevice,
      includeCategory: includeCategory ?? this.includeCategory,
      separator: separator ?? this.separator,
    );
  }

  String generateFilename(ScreenshotItem item) {
    final parts = <String>[];
    final dt = item.takenAt;
    String two(int n) => n.toString().padLeft(2, '0');

    if (includeDate) {
      parts.add('${dt.year}-${two(dt.month)}-${two(dt.day)}');
    }
    if (includeTime) {
      parts.add('${two(dt.hour)}-${two(dt.minute)}-${two(dt.second)}');
    }
    if (includeLocation && item.location != null) {
      final locSlug = _slugify(item.location!.shortLabel);
      if (locSlug.isNotEmpty) parts.add(locSlug);
    }
    if (includeApp && item.sourceApp != null && item.sourceApp!.trim().isNotEmpty) {
      final appSlug = _slugify(item.sourceApp!);
      if (appSlug.isNotEmpty) parts.add(appSlug);
    }
    if (includeDevice && item.deviceModel != null && item.deviceModel!.trim().isNotEmpty) {
      final devSlug = _slugify(item.deviceModel!);
      if (devSlug.isNotEmpty) parts.add(devSlug);
    }
    if (includeCategory) {
      parts.add(item.category.slug);
    }

    if (parts.isEmpty) {
      parts.add(_slugify(item.displayTitle));
    }

    final ext = item.fileExtension.isEmpty ? 'png' : item.fileExtension.toLowerCase();
    return '${parts.join(separator)}.$ext';
  }

  String get patternPreview {
    final parts = <String>[];
    if (includeDate) parts.add('{date}');
    if (includeTime) parts.add('{time}');
    if (includeLocation) parts.add('{location}');
    if (includeApp) parts.add('{app}');
    if (includeDevice) parts.add('{device}');
    if (includeCategory) parts.add('{category}');
    if (parts.isEmpty) parts.add('{title}');
    return '${parts.join(separator)}.png';
  }

  static String _slugify(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return cleaned.length > 26 ? cleaned.substring(0, 26) : cleaned;
  }

  Map<String, dynamic> toJson() => {
        'includeDate': includeDate,
        'includeTime': includeTime,
        'includeLocation': includeLocation,
        'includeApp': includeApp,
        'includeDevice': includeDevice,
        'includeCategory': includeCategory,
        'separator': separator,
      };

  factory NamingTemplate.fromJson(Map<String, dynamic> json) {
    return NamingTemplate(
      includeDate: (json['includeDate'] as bool?) ?? true,
      includeTime: (json['includeTime'] as bool?) ?? true,
      includeLocation: (json['includeLocation'] as bool?) ?? true,
      includeApp: (json['includeApp'] as bool?) ?? true,
      includeDevice: (json['includeDevice'] as bool?) ?? false,
      includeCategory: (json['includeCategory'] as bool?) ?? true,
      separator: (json['separator'] as String?) ?? '_',
    );
  }
}

/// Complete record representing one screenshot and all its extracted & user metadata.
class ScreenshotItem {
  const ScreenshotItem({
    required this.id,
    required this.originalFilename,
    required this.displayTitle,
    required this.takenAt,
    required this.timestampSource,
    required this.fileSizeBytes,
    required this.format,
    required this.fileExtension,
    required this.width,
    required this.height,
    required this.category,
    this.location,
    this.sourceApp,
    this.deviceMake,
    this.deviceModel,
    this.software,
    this.colorSpace,
    this.orientation,
    this.timezoneLabel,
    this.tags = const [],
    this.notes = '',
    this.isFavorite = false,
    this.isSample = false,
    this.sampleKind,
    this.rawMetadata = const {},
    this.imageBytes,
    this.asset,
    this.albumName,
    this.relativePath,
    this.isScreenshot = false,
    this.metadataEnriched = false,
    this.sourceUrl,
    this.namingPattern,
  });

  final String id;
  final String originalFilename;
  final String displayTitle;
  final DateTime takenAt;
  final TimestampSource timestampSource;
  final int fileSizeBytes;
  final String format;
  final String fileExtension;
  final int width;
  final int height;
  final ScreenshotCategory category;
  final GeoLocation? location;
  final String? sourceApp;
  final String? deviceMake;
  final String? deviceModel;
  final String? software;
  final String? colorSpace;
  final String? orientation;
  final String? timezoneLabel;
  final List<String> tags;
  final String notes;
  final bool isFavorite;
  final bool isSample;
  final String? sampleKind;
  final Map<String, String> rawMetadata;

  /// In-memory bytes for real user-imported images (not stored in SharedPreferences).
  final Uint8List? imageBytes;

  /// Live device gallery asset handle (`photo_manager`).
  final AssetEntity? asset;

  /// Device album name (e.g. `Screenshots`, `Camera`, `WhatsApp Images`).
  final String? albumName;

  /// Device folder relative path (e.g. `Pictures/Screenshots/`).
  final String? relativePath;

  /// Whether this item is detected as a screenshot.
  final bool isScreenshot;

  /// Whether full EXIF bytes have been parsed for this live gallery asset.
  final bool metadataEnriched;

  /// Optional webpage URL embedded in screenshot metadata (e.g. Samsung "Captured from").
  final String? sourceUrl;

  /// Detected phone screenshot naming convention (e.g. `Samsung One UI`, `Xiaomi / HyperOS`).
  final String? namingPattern;

  bool get hasGps => location != null && location!.hasCoordinates;
  bool get hasLocation => location != null && location!.displayLabel.isNotEmpty;

  String get deviceLabel {
    final parts = [
      if (deviceMake != null && deviceMake!.trim().isNotEmpty) deviceMake!.trim(),
      if (deviceModel != null && deviceModel!.trim().isNotEmpty) deviceModel!.trim(),
    ];
    if (parts.isEmpty) return 'Unknown device';
    if (parts.length == 2 &&
        parts[1].toLowerCase().contains(parts[0].toLowerCase())) {
      return parts[1];
    }
    return parts.join(' ');
  }

  String get resolutionLabel {
    if (width <= 0 || height <= 0) return 'Unknown';
    return '$width × $height px';
  }

  String get aspectRatioLabel {
    if (width <= 0 || height <= 0) return '—';
    int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
    final g = gcd(width, height);
    final rw = width ~/ g;
    final rh = height ~/ g;
    if (rw <= 32 && rh <= 32) return '$rw:$rh';
    final ratio = width / height;
    if ((ratio - 0.46).abs() < 0.03) return '9:19.5';
    if ((ratio - 0.5625).abs() < 0.03) return '9:16';
    if ((ratio - 1.7778).abs() < 0.05) return '16:9';
    if ((ratio - 1.3333).abs() < 0.05) return '4:3';
    return '${ratio.toStringAsFixed(2)}:1';
  }

  String get formattedSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  ScreenshotItem copyWith({
    String? id,
    String? originalFilename,
    String? displayTitle,
    DateTime? takenAt,
    TimestampSource? timestampSource,
    int? fileSizeBytes,
    String? format,
    String? fileExtension,
    int? width,
    int? height,
    ScreenshotCategory? category,
    GeoLocation? location,
    bool clearLocation = false,
    String? sourceApp,
    String? deviceMake,
    String? deviceModel,
    String? software,
    String? colorSpace,
    String? orientation,
    String? timezoneLabel,
    List<String>? tags,
    String? notes,
    bool? isFavorite,
    bool? isSample,
    String? sampleKind,
    Map<String, String>? rawMetadata,
    Uint8List? imageBytes,
    AssetEntity? asset,
    String? albumName,
    String? relativePath,
    bool? isScreenshot,
    bool? metadataEnriched,
    String? sourceUrl,
    String? namingPattern,
  }) {
    return ScreenshotItem(
      id: id ?? this.id,
      originalFilename: originalFilename ?? this.originalFilename,
      displayTitle: displayTitle ?? this.displayTitle,
      takenAt: takenAt ?? this.takenAt,
      timestampSource: timestampSource ?? this.timestampSource,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      format: format ?? this.format,
      fileExtension: fileExtension ?? this.fileExtension,
      width: width ?? this.width,
      height: height ?? this.height,
      category: category ?? this.category,
      location: clearLocation ? null : (location ?? this.location),
      sourceApp: sourceApp ?? this.sourceApp,
      deviceMake: deviceMake ?? this.deviceMake,
      deviceModel: deviceModel ?? this.deviceModel,
      software: software ?? this.software,
      colorSpace: colorSpace ?? this.colorSpace,
      orientation: orientation ?? this.orientation,
      timezoneLabel: timezoneLabel ?? this.timezoneLabel,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      isSample: isSample ?? this.isSample,
      sampleKind: sampleKind ?? this.sampleKind,
      rawMetadata: rawMetadata ?? this.rawMetadata,
      imageBytes: imageBytes ?? this.imageBytes,
      asset: asset ?? this.asset,
      albumName: albumName ?? this.albumName,
      relativePath: relativePath ?? this.relativePath,
      isScreenshot: isScreenshot ?? this.isScreenshot,
      metadataEnriched: metadataEnriched ?? this.metadataEnriched,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      namingPattern: namingPattern ?? this.namingPattern,
    );
  }

  Map<String, dynamic> toJson({NamingTemplate? template}) => {
        'id': id,
        'originalFilename': originalFilename,
        if (template != null) 'smartMetadataName': template.generateFilename(this),
        'displayTitle': displayTitle,
        'takenAt': takenAt.toIso8601String(),
        'timestampSource': timestampSource.name,
        'fileSizeBytes': fileSizeBytes,
        'format': format,
        'fileExtension': fileExtension,
        'width': width,
        'height': height,
        'category': category.name,
        'location': location?.toJson(),
        'sourceApp': sourceApp,
        'deviceMake': deviceMake,
        'deviceModel': deviceModel,
        'software': software,
        'colorSpace': colorSpace,
        'orientation': orientation,
        'timezoneLabel': timezoneLabel,
        'tags': tags,
        'notes': notes,
        'isFavorite': isFavorite,
        'isSample': isSample,
        'sampleKind': sampleKind,
        'albumName': albumName,
        'relativePath': relativePath,
        'isScreenshot': isScreenshot,
        'sourceUrl': sourceUrl,
        'namingPattern': namingPattern,
        'rawMetadata': rawMetadata,
      };

  factory ScreenshotItem.fromJson(Map<String, dynamic> json) {
    final rawMap = <String, String>{};
    if (json['rawMetadata'] is Map) {
      (json['rawMetadata'] as Map).forEach((k, v) {
        rawMap[k.toString()] = v.toString();
      });
    }
    return ScreenshotItem(
      id: (json['id'] as String?) ?? '',
      originalFilename: (json['originalFilename'] as String?) ?? 'screenshot.png',
      displayTitle: (json['displayTitle'] as String?) ?? 'Screenshot',
      takenAt: DateTime.tryParse((json['takenAt'] as String?) ?? '') ?? DateTime.now(),
      timestampSource: TimestampSource.fromName(json['timestampSource'] as String?),
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      format: (json['format'] as String?) ?? 'PNG',
      fileExtension: (json['fileExtension'] as String?) ?? 'png',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      category: ScreenshotCategory.fromName(json['category'] as String?),
      location: json['location'] is Map<String, dynamic>
          ? GeoLocation.fromJson(json['location'] as Map<String, dynamic>)
          : null,
      sourceApp: json['sourceApp'] as String?,
      deviceMake: json['deviceMake'] as String?,
      deviceModel: json['deviceModel'] as String?,
      software: json['software'] as String?,
      colorSpace: json['colorSpace'] as String?,
      orientation: json['orientation'] as String?,
      timezoneLabel: json['timezoneLabel'] as String?,
      tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      notes: (json['notes'] as String?) ?? '',
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      isSample: (json['isSample'] as bool?) ?? false,
      sampleKind: json['sampleKind'] as String?,
      albumName: json['albumName'] as String?,
      relativePath: json['relativePath'] as String?,
      isScreenshot: (json['isScreenshot'] as bool?) ?? false,
      sourceUrl: json['sourceUrl'] as String?,
      namingPattern: json['namingPattern'] as String?,
      rawMetadata: rawMap,
    );
  }
}

enum SortOption {
  newest('Newest first', Icons.arrow_downward),
  oldest('Oldest first', Icons.arrow_upward),
  name('Smart name', Icons.sort_by_alpha),
  location('Location', Icons.location_on_outlined),
  size('Largest size', Icons.storage_outlined);

  const SortOption(this.label, this.icon);
  final String label;
  final IconData icon;
}

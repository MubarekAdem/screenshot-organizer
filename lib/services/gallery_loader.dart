import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/screenshot_item.dart';
import 'metadata_parser.dart';

enum GalleryAccessState { unsupported, granted, limited, denied }

class GalleryPageResult {
  const GalleryPageResult({
    required this.items,
    required this.totalCount,
    required this.hasMore,
  });

  final List<ScreenshotItem> items;
  final int totalCount;
  final bool hasMore;
}

/// Automatically accesses device photos & screenshots through MediaStore/PhotoKit.
class GalleryLoader {
  bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  AssetPathEntity? _allAlbum;
  final Map<String, String> _assetAlbumNames = {};

  Future<GalleryAccessState> requestPermission() async {
    if (!isSupported) return GalleryAccessState.unsupported;
    final state = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.image,
          mediaLocation: true,
        ),
        iosAccessLevel: IosAccessLevel.readWrite,
      ),
    );
    if (state == PermissionState.authorized) return GalleryAccessState.granted;
    if (state == PermissionState.limited) return GalleryAccessState.limited;
    return GalleryAccessState.denied;
  }

  Future<void> openSettings() => PhotoManager.openSetting();

  /// Loads albums to map assets to their real album names (e.g. Screenshots, Camera, WhatsApp).
  Future<void> _refreshAlbums() async {
    _assetAlbumNames.clear();
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );

    if (albums.isEmpty) {
      _allAlbum = null;
      return;
    }

    _allAlbum = albums.firstWhere(
      (a) => a.isAll,
      orElse: () => albums.first,
    );

    // Index individual album names for smart Screenshot / app folder detection.
    for (final album in albums) {
      if (album.isAll) continue;
      final count = await album.assetCountAsync;
      if (count == 0) continue;
      final sampleCap = count > 600 ? 600 : count;
      final assets = await album.getAssetListRange(start: 0, end: sampleCap);
      for (final asset in assets) {
        _assetAlbumNames.putIfAbsent(asset.id, () => album.name);
      }
    }
  }

  Future<GalleryPageResult> loadPage({
    required int page,
    int pageSize = 200,
    bool refreshAlbums = false,
  }) async {
    if (!isSupported) {
      return const GalleryPageResult(items: [], totalCount: 0, hasMore: false);
    }

    if (refreshAlbums || _allAlbum == null) {
      await _refreshAlbums();
    }
    final all = _allAlbum;
    if (all == null) {
      return const GalleryPageResult(items: [], totalCount: 0, hasMore: false);
    }

    final total = await all.assetCountAsync;
    final assets = await all.getAssetListPaged(page: page, size: pageSize);
    final items = assets.map(_fromAsset).toList();
    final loadedSoFar = (page + 1) * pageSize;

    return GalleryPageResult(
      items: items,
      totalCount: total,
      hasMore: loadedSoFar < total && assets.isNotEmpty,
    );
  }

  ScreenshotItem _fromAsset(AssetEntity asset) {
    final filename = (asset.title != null && asset.title!.trim().isNotEmpty)
        ? asset.title!.trim()
        : '${asset.id}.jpg';
    final relPath = asset.relativePath ?? '';
    final albumName = _assetAlbumNames[asset.id] ?? _inferAlbumFromPath(relPath);
    final ext = _extractExtension(filename, asset.mimeType);
    final format = _formatFromMime(asset.mimeType, ext);

    final parsed = MetadataParser.parseFilename(filename);
    final isScreenshot = parsed.isScreenshot ||
        _detectIsScreenshot(filename, relPath, albumName);
    final sourceApp = parsed.app ?? _inferAppFromAlbum(albumName, relPath);

    final created = asset.createDateTime;
    final hasValidCreate = created.year >= 1995;
    final takenAt = hasValidCreate
        ? created
        : (parsed.dateTime ?? asset.modifiedDateTime);
    final tsSource = hasValidCreate
        ? TimestampSource.exifOriginal
        : (parsed.dateTime != null
            ? TimestampSource.filename
            : TimestampSource.fileModified);

    final lat = asset.latitude;
    final lng = asset.longitude;
    final hasInlineGps =
        lat != null && lng != null && (lat.abs() > 0.0001 || lng.abs() > 0.0001);

    final location = hasInlineGps
        ? GeoLocation(
            placeName: '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
            latitude: lat,
            longitude: lng,
          )
        : null;

    final category = MetadataParser.classifyCategory(
      filename: '$albumName $filename',
      sourceApp: sourceApp,
      hasGps: hasInlineGps,
    );

    final title = MetadataParser.buildDisplayTitle(
      filename: filename,
      sourceApp: sourceApp,
      isScreenshot: isScreenshot,
    );
    final raw = <String, String>{
      'MediaStore.ID': asset.id,
      'File.OriginalName': filename,
      if (albumName != null && albumName.isNotEmpty) 'Gallery.Album': albumName,
      if (relPath.isNotEmpty) 'File.RelativePath': relPath,
      if (asset.mimeType != null) 'File.MimeType': asset.mimeType!,
      'Image.Width': '${asset.orientatedWidth} px',
      'Image.Height': '${asset.orientatedHeight} px',
      'Image.Orientation': '${asset.orientation}°',
      'Parser.IsScreenshot': isScreenshot ? 'Yes' : 'No',
      'Parser.NamingPattern': ?parsed.deviceHint,
      'Parser.DetectedApp': ?sourceApp,
    };

    return ScreenshotItem(
      id: asset.id,
      originalFilename: filename,
      displayTitle: title,
      takenAt: takenAt,
      timestampSource: tsSource,
      fileSizeBytes: 0,
      format: format,
      fileExtension: ext,
      width: asset.orientatedWidth,
      height: asset.orientatedHeight,
      category: category,
      location: location,
      sourceApp: sourceApp,
      deviceModel: parsed.deviceHint,
      orientation: '${asset.orientation}°',
      timezoneLabel: _formatTz(takenAt),
      tags: [
        if (isScreenshot) 'screenshot',
        if (category != ScreenshotCategory.unsorted) category.slug,
        if (sourceApp != null && sourceApp.isNotEmpty)
          sourceApp.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
        if (hasInlineGps) 'geotagged',
      ],
      isFavorite: asset.isFavorite,
      isSample: false,
      rawMetadata: raw,
      asset: asset,
      albumName: albumName,
      relativePath: relPath.isEmpty ? null : relPath,
      isScreenshot: isScreenshot,
      namingPattern: parsed.deviceHint,
      metadataEnriched: false,
    );
  }

  /// Quickly checks `latlngAsync()` for an asset without loading full bytes.
  Future<GeoLocation?> fetchQuickGps(AssetEntity asset) async {
    try {
      final ll = await asset.latlngAsync();
      if (ll == null) return null;
      if (ll.latitude.abs() < 0.0001 && ll.longitude.abs() < 0.0001) {
        return null;
      }
      return GeoLocation(
        placeName:
            '${ll.latitude.toStringAsFixed(4)}, ${ll.longitude.toStringAsFixed(4)}',
        latitude: ll.latitude,
        longitude: ll.longitude,
      );
    } catch (_) {
      return null;
    }
  }

  /// Reads full EXIF tags, embedded URLs, GPS altitude, device make/model, software, and byte size.
  Future<ScreenshotItem> enrichMetadata(ScreenshotItem item) async {
    final asset = item.asset;
    if (asset == null) return item;

    try {
      final resolvedTitle = await asset.titleAsync;
      final realFilename = resolvedTitle.trim().isNotEmpty
          ? resolvedTitle.trim()
          : item.originalFilename;
      final quickGps = item.hasGps ? item.location : await fetchQuickGps(asset);
      final bytes = await asset.originBytes;
      final fileSize = bytes?.length ?? item.fileSizeBytes;
      if (bytes == null || bytes.isEmpty) {
        return item.copyWith(
          originalFilename: realFilename,
          location: quickGps ?? item.location,
          fileSizeBytes: fileSize,
          metadataEnriched: true,
        );
      }

      final parsed = await MetadataParser.fromBytes(
        bytes: bytes,
        filename: realFilename,
        fallbackModified: item.takenAt,
      );

      final mergedRaw = <String, String>{
        ...item.rawMetadata,
        ...parsed.rawMetadata,
      };
      final bestLocation = (item.location?.isManual ?? false)
          ? item.location
          : (parsed.location ?? quickGps ?? item.location);

      return item.copyWith(
        originalFilename: realFilename,
        takenAt: item.timestampSource == TimestampSource.manual
            ? item.takenAt
            : (parsed.timestampSource == TimestampSource.exifOriginal
                ? parsed.takenAt
                : item.takenAt),
        timestampSource: item.timestampSource == TimestampSource.manual
            ? item.timestampSource
            : (parsed.timestampSource == TimestampSource.exifOriginal
                ? parsed.timestampSource
                : item.timestampSource),
        fileSizeBytes: fileSize,
        format: parsed.format,
        width: parsed.width > 0 ? parsed.width : item.width,
        height: parsed.height > 0 ? parsed.height : item.height,
        location: bestLocation,
        sourceApp: item.sourceApp ?? parsed.sourceApp,
        deviceMake: parsed.deviceMake ?? item.deviceMake,
        deviceModel: parsed.deviceModel ?? item.deviceModel,
        software: parsed.software ?? item.software,
        colorSpace: parsed.colorSpace ?? item.colorSpace,
        orientation: parsed.orientation ?? item.orientation,
        sourceUrl: parsed.sourceUrl ?? item.sourceUrl,
        namingPattern: parsed.namingPattern ?? item.namingPattern,
        rawMetadata: mergedRaw,
        metadataEnriched: true,
      );
    } catch (_) {
      return item.copyWith(metadataEnriched: true);
    }
  }

  static bool _detectIsScreenshot(
    String filename,
    String relPath,
    String? albumName,
  ) {
    final combined = '$filename $relPath ${albumName ?? ''}'.toLowerCase();
    return combined.contains('screenshot') ||
        combined.contains('screen shot') ||
        combined.contains('screen_shot') ||
        combined.contains('screen capture');
  }

  static String? _inferAlbumFromPath(String relPath) {
    final cleaned = relPath.replaceAll('\\', '/').trim();
    if (cleaned.isEmpty) return null;
    final parts = cleaned.split('/').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.last;
  }

  static String? _inferAppFromAlbum(String? albumName, String relPath) {
    final text = '${albumName ?? ''} $relPath'.toLowerCase();
    if (text.contains('whatsapp')) return 'WhatsApp';
    if (text.contains('telegram')) return 'Telegram';
    if (text.contains('instagram')) return 'Instagram';
    if (text.contains('tiktok')) return 'TikTok';
    if (text.contains('snapchat')) return 'Snapchat';
    if (text.contains('twitter') || text.contains('/x/')) return 'X / Twitter';
    if (text.contains('camera') || text.contains('dcim/camera')) return 'Camera';
    if (text.contains('screenshot')) return 'Screenshot';
    if (text.contains('download')) return 'Downloads';
    return albumName;
  }

  static String _extractExtension(String filename, String? mimeType) {
    final dot = filename.lastIndexOf('.');
    if (dot > 0 && dot < filename.length - 1) {
      return filename.substring(dot + 1).toLowerCase();
    }
    if (mimeType != null) {
      if (mimeType.contains('png')) return 'png';
      if (mimeType.contains('webp')) return 'webp';
      if (mimeType.contains('heic') || mimeType.contains('heif')) return 'heic';
    }
    return 'jpg';
  }

  static String _formatFromMime(String? mime, String ext) {
    if (mime != null) {
      if (mime.contains('png')) return 'PNG';
      if (mime.contains('webp')) return 'WebP';
      if (mime.contains('heic')) return 'HEIC';
      if (mime.contains('heif')) return 'HEIF';
      if (mime.contains('jpeg') || mime.contains('jpg')) return 'JPEG';
    }
    return ext.toUpperCase();
  }

  static String _formatTz(DateTime dt) {
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final h = offset.inHours.abs().toString().padLeft(2, '0');
    final m = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return 'UTC$sign$h:$m';
  }
}

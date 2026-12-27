import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:exif/exif.dart';
import '../models/screenshot_item.dart';

/// Parses real EXIF tags, embedded source URLs, PNG/JPEG headers, and
/// screenshot naming patterns across Samsung, Xiaomi/Redmi/POCO, OPPO/Realme/OnePlus,
/// Vivo/iQOO, Huawei/Honor, Tecno/Infinix/itel, Google Pixel, Motorola, Nothing,
/// iOS, macOS, and Windows.
abstract final class MetadataParser {
  static Future<ScreenshotItem> fromBytes({
    required Uint8List bytes,
    required String filename,
    DateTime? fallbackModified,
  }) async {
    final ext = _extractExtension(filename);
    final format = _detectFormat(bytes, ext);
    final rawMap = <String, String>{};

    // 1. Extract EXIF tags if present.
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

    // 3. Parse smart metadata directly from phone screenshot filename conventions.
    final filenameInfo = parseFilename(filename);

    // 4. Extract optional "Captured from" source URL (Samsung SEF / XMP / EXIF comment).
    final sourceUrl = extractEmbeddedUrl(bytes, exifTags);

    // 5. Resolve capture timestamp priority:
    //    EXIF Original > Digitized > DateTime > Filename > Fallback.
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

    // 6. Extract GPS coordinates if embedded in EXIF.
    final location = _extractGps(exifTags);

    // 7. Device & capture properties.
    final make = exifTags['Image Make']?.printable.trim();
    final model = exifTags['Image Model']?.printable.trim();
    final software = exifTags['Image Software']?.printable.trim();
    final orientation = exifTags['Image Orientation']?.printable.trim();
    final colorSpace = exifTags['EXIF ColorSpace']?.printable.trim();

    final sourceApp = filenameInfo.app ??
        _inferAppFromUrl(sourceUrl) ??
        _inferAppFromSoftware(software);
    final inferredModel = (model != null && model.isNotEmpty)
        ? model
        : filenameInfo.deviceHint;
    final category = classifyCategory(
      filename: filename,
      sourceApp: sourceApp,
      sourceUrl: sourceUrl,
      hasGps: location?.hasCoordinates ?? false,
    );

    final displayTitle = buildDisplayTitle(
      filename: filename,
      sourceApp: sourceApp,
      isScreenshot: filenameInfo.isScreenshot,
    );

    rawMap.putIfAbsent('File.OriginalName', () => filename);
    rawMap.putIfAbsent('File.Format', () => format);
    rawMap.putIfAbsent('File.SizeBytes', () => bytes.length.toString());
    if (width > 0 && height > 0) {
      rawMap.putIfAbsent('Image.Width', () => '$width px');
      rawMap.putIfAbsent('Image.Height', () => '$height px');
    }
    rawMap.putIfAbsent('Parser.TimestampSource', () => source.label);
    if (filenameInfo.deviceHint != null) {
      rawMap.putIfAbsent('Parser.NamingPattern', () => filenameInfo.deviceHint!);
    }
    if (sourceApp != null) {
      rawMap.putIfAbsent('Parser.DetectedApp', () => sourceApp);
    }
    if (sourceUrl != null) {
      rawMap.putIfAbsent('Samsung.CapturedFrom', () => sourceUrl);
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
      tags: _autoTags(sourceApp, category, location != null, filenameInfo.isScreenshot),
      isSample: false,
      isScreenshot: filenameInfo.isScreenshot,
      sourceUrl: sourceUrl,
      namingPattern: filenameInfo.deviceHint,
      rawMetadata: rawMap,
      imageBytes: bytes,
    );
  }

  /// Extracts timestamp, source app (including package names), screenshot flag,
  /// and OEM naming pattern across Samsung, Chinese Android OEMs, Pixel, iOS, and desktop.
  static ParsedFilenameInfo parseFilename(String filename) {
    final baseRaw = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;

    // Strip duplicate counters like " (1)", "(2)", " - Copy", etc.
    final base = baseRaw
        .replaceAll(RegExp(r'\s*\(\d+\)\s*$'), '')
        .replaceAll(RegExp(r'\s*-\s*Copy(?:\s*\d+)?$', caseSensitive: false), '')
        .trim();

    final lowerBase = base.toLowerCase();
    final isScreenshot = lowerBase.startsWith('screenshot') ||
        lowerBase.startsWith('screen shot') ||
        lowerBase.startsWith('screen_shot') ||
        lowerBase.startsWith('smartselect') ||
        lowerBase.startsWith('scrollcapture') ||
        lowerBase.startsWith('capture') ||
        RegExp(r'^s\d{8}[_\-]\d{6}', caseSensitive: false).hasMatch(base);

    DateTime? dt;
    String? deviceHint;
    String? trailingToken;

    // Pattern A: Samsung One UI / SmartSelect / ScrollCapture / Vivo / Huawei / Honor
    //   Screenshot_20261218_081944_YouTube.jpg
    //   Screenshot_20261218_081944_Samsung Internet.jpg
    //   Screenshot_20261218_081944_com.google.android.youtube.jpg
    //   SmartSelect_20261218_081944_Chrome.jpg
    //   ScrollCapture_20261218_081944_Telegram.jpg
    //   Screenshot_20261218-081944_Chrome.png
    //   Screenshot_20261218-081944-123.png
    //   Screenshot_20261218-081944.png
    final standardAndroid = RegExp(
      r'^(Screenshots?|Screen[_\s]Shot|SmartSelect|ScrollCapture)[_\-\s](\d{4})(\d{2})(\d{2})[_\-\s](\d{2})(\d{2})(\d{2})(?:[_\-\s](\d{1,4}))?(?:[_\-\s](.+))?$',
      caseSensitive: false,
    ).firstMatch(base);
    if (standardAndroid != null) {
      final prefix = standardAndroid.group(1)!.toLowerCase();
      dt = _safeDate(
        int.parse(standardAndroid.group(2)!),
        int.parse(standardAndroid.group(3)!),
        int.parse(standardAndroid.group(4)!),
        int.parse(standardAndroid.group(5)!),
        int.parse(standardAndroid.group(6)!),
        int.parse(standardAndroid.group(7)!),
      );
      final suffix = standardAndroid.group(9)?.trim();
      final sepAfterDate = base.contains(
        '${standardAndroid.group(2)}${standardAndroid.group(3)}${standardAndroid.group(4)}_${standardAndroid.group(5)}',
      );
      trailingToken = suffix;

      if (prefix == 'smartselect' || prefix == 'scrollcapture') {
        deviceHint = 'Samsung One UI';
      } else if (suffix != null && _looksLikePackageName(suffix)) {
        deviceHint = 'Huawei / Honor';
      } else if (sepAfterDate && suffix != null && suffix.isNotEmpty) {
        deviceHint = 'Samsung One UI';
      } else if (sepAfterDate) {
        deviceHint = 'Samsung / Vivo / Huawei';
      } else if (standardAndroid.group(8) != null && suffix == null) {
        deviceHint = 'Pixel / Tecno / Infinix';
      } else {
        deviceHint = 'Android Screenshot';
      }
    }

    // Pattern B: Xiaomi / Redmi / POCO (MIUI / HyperOS) & OPPO / Realme / OnePlus (ColorOS)
    //   Screenshot_2026-12-18-08-19-44-123_com.google.android.youtube.jpg
    //   Screenshot_2026-12-18-08-19-44-12_3f4a5b6c7d8e9f.jpg
    //   Screenshot_2026-12-18-08-19-44_com.whatsapp.png
    //   Screenshot_2026_12_18_08_19_44_YouTube.png
    if (dt == null) {
      final dashedAndroid = RegExp(
        r'^(Screenshots?)[_\-\s](\d{4})[\-_.](\d{2})[\-_.](\d{2})[\-_.T\s](\d{2})[\-_.:](\d{2})[\-_.:](\d{2})(?:[\-_.](\d{1,4}))?(?:[_\-\s](.+))?$',
        caseSensitive: false,
      ).firstMatch(base);
      if (dashedAndroid != null) {
        dt = _safeDate(
          int.parse(dashedAndroid.group(2)!),
          int.parse(dashedAndroid.group(3)!),
          int.parse(dashedAndroid.group(4)!),
          int.parse(dashedAndroid.group(5)!),
          int.parse(dashedAndroid.group(6)!),
          int.parse(dashedAndroid.group(7)!),
        );
        final suffix = dashedAndroid.group(9)?.trim();
        trailingToken = suffix;
        if (suffix != null && _looksLikePackageName(suffix)) {
          deviceHint = 'Xiaomi / Redmi / POCO';
        } else if (suffix != null && _looksLikeHexHash(suffix)) {
          deviceHint = 'OPPO / Realme / OnePlus';
        } else {
          deviceHint = 'Android Screenshot';
        }
      }
    }

    // Pattern C: Older ColorOS / Huawei / Meizu compact "S20261218-081944" or "S20261218_081944"
    if (dt == null) {
      final shortPrefix = RegExp(
        r'^S(\d{4})(\d{2})(\d{2})[_\-](\d{2})(\d{2})(\d{2})(?:[_\-](.+))?$',
        caseSensitive: false,
      ).firstMatch(base);
      if (shortPrefix != null) {
        dt = _safeDate(
          int.parse(shortPrefix.group(1)!),
          int.parse(shortPrefix.group(2)!),
          int.parse(shortPrefix.group(3)!),
          int.parse(shortPrefix.group(4)!),
          int.parse(shortPrefix.group(5)!),
          int.parse(shortPrefix.group(6)!),
        );
        trailingToken = shortPrefix.group(7)?.trim();
        deviceHint = 'OPPO / Realme / Huawei';
      }
    }

    // Pattern D: Vivo alternate "Screenshot_2026_1218_081944"
    if (dt == null) {
      final vivoPattern = RegExp(
        r'^Screenshot[_\-](\d{4})[_\-](\d{2})(\d{2})[_\-](\d{2})(\d{2})(\d{2})(?:[_\-](.+))?$',
        caseSensitive: false,
      ).firstMatch(base);
      if (vivoPattern != null) {
        dt = _safeDate(
          int.parse(vivoPattern.group(1)!),
          int.parse(vivoPattern.group(2)!),
          int.parse(vivoPattern.group(3)!),
          int.parse(vivoPattern.group(4)!),
          int.parse(vivoPattern.group(5)!),
          int.parse(vivoPattern.group(6)!),
        );
        trailingToken = vivoPattern.group(7)?.trim();
        deviceHint = 'Vivo / iQOO';
      }
    }

    // Pattern E: macOS / iOS / Windows ("Screenshot 2026-12-18 at 8.19.44 AM")
    if (dt == null) {
      final desktopPattern = RegExp(
        r'(\d{4})[\-_.](\d{2})[\-_.](\d{2})(?:\s+at\s+|\s+|T|[_\-])(\d{1,2})[\-_.:]?(\d{2})(?:[\-_.:]?(\d{2}))?(?:\s*([AP]M))?',
        caseSensitive: false,
      ).firstMatch(base);
      if (desktopPattern != null) {
        var hour = int.parse(desktopPattern.group(4)!);
        final minute = int.parse(desktopPattern.group(5)!);
        final second = desktopPattern.group(6) != null ? int.parse(desktopPattern.group(6)!) : 0;
        final ampm = desktopPattern.group(7)?.toUpperCase();
        if (ampm == 'PM' && hour < 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;
        dt = _safeDate(
          int.parse(desktopPattern.group(1)!),
          int.parse(desktopPattern.group(2)!),
          int.parse(desktopPattern.group(3)!),
          hour,
          minute,
          second,
        );
        if (lowerBase.contains('screen shot') || lowerBase.contains(' at ')) {
          deviceHint = 'iOS / macOS';
        } else if (lowerBase.startsWith('screenshot ')) {
          deviceHint = 'Windows / Desktop';
        } else if (lowerBase.startsWith('img_')) {
          deviceHint = 'Camera / Android';
        } else if (lowerBase.startsWith('pxl_')) {
          deviceHint = 'Google Pixel Camera';
        }
      }
    }

    // Pattern F: Date-only fallback (2026-12-18)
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

    // Resolve the source app cleanly from trailing token (exact name or package ID).
    String? app = _resolveTrailingApp(trailingToken);

    // Fallback: keyword scan across the whole filename if no trailing app token resolved.
    app ??= _matchAppKeyword(lowerBase);

    return ParsedFilenameInfo(
      dateTime: dt,
      app: app,
      deviceHint: deviceHint,
      isScreenshot: isScreenshot,
    );
  }

  static String? _resolveTrailingApp(String? rawToken) {
    if (rawToken == null) return null;
    // Trim trailing edit/copy counters like "_edit", "_1", "_01", "_compressed"
    var token = rawToken
        .replaceAll(RegExp(r'[_\-](?:edit|edited|crop|cropped|copy|compressed|\d{1,3})$', caseSensitive: false), '')
        .trim();
    if (token.isEmpty) return null;

    // Ignore pure numbers (sequence counters like "123") or random ColorOS hex hashes ("3f4a5b6c7d8e9f").
    if (RegExp(r'^\d+$').hasMatch(token)) return null;
    if (_looksLikeHexHash(token)) return null;

    final lower = token.toLowerCase();
    if (lower == 'lockscreen' || lower == 'lock screen') return 'Lock Screen';
    if (lower == 'launcher' || lower == 'home' || lower == 'one ui home' || lower == 'nexuslauncher') {
      return 'Home Screen';
    }
    if (lower == 'systemui' || lower == 'system ui') return 'System UI';

    // Check Android package names (Xiaomi/Redmi/POCO/Huawei/Honor/OPPO/Transsion).
    if (_looksLikePackageName(token)) {
      return resolvePackageName(token);
    }

    // Check well-known human-readable aliases (preserving official casing like "YouTube", "iOS", "WhatsApp").
    final keywordMatch = _matchAppKeyword(lower);
    if (keywordMatch != null && token.length <= keywordMatch.length + 5) {
      return keywordMatch;
    }

    // Otherwise preserve the Samsung/Android app label cleanly (e.g. "Zemen Bank", "Feres", "Telebirr").
    final pretty = token
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (pretty.length < 2) return null;
    // Keep mixed-case tokens like "YouTube" / "WhatsApp" / "eBay" intact.
    if (RegExp(r'[a-z][A-Z]').hasMatch(pretty)) return pretty;
    return _titleCase(pretty);
  }

  /// Resolves Android package IDs (common in Xiaomi/HyperOS, Huawei/EMUI, Honor, OPPO) to friendly app names.
  static String resolvePackageName(String pkg) {
    final lower = pkg.toLowerCase().trim();
    const knownPackages = <String, String>{
      'com.google.android.youtube': 'YouTube',
      'com.google.android.apps.youtube.music': 'YouTube Music',
      'app.revanced.android.youtube': 'YouTube',
      'com.android.chrome': 'Chrome',
      'com.sec.android.app.sbrowser': 'Samsung Internet',
      'org.mozilla.firefox': 'Firefox',
      'com.brave.browser': 'Brave',
      'com.microsoft.emmx': 'Edge',
      'com.opera.browser': 'Opera',
      'com.whatsapp': 'WhatsApp',
      'com.whatsapp.w4b': 'WhatsApp Business',
      'org.telegram.messenger': 'Telegram',
      'org.telegram.plus': 'Telegram',
      'org.thunderdog.challegram': 'Telegram X',
      'com.instagram.android': 'Instagram',
      'com.instagram.barcelona': 'Threads',
      'com.zhiliaoapp.musically': 'TikTok',
      'com.ss.android.ugc.trill': 'TikTok',
      'com.ss.android.ugc.aweme': 'Douyin',
      'com.facebook.katana': 'Facebook',
      'com.facebook.lite': 'Facebook Lite',
      'com.facebook.orca': 'Messenger',
      'com.twitter.android': 'X / Twitter',
      'com.snapchat.android': 'Snapchat',
      'com.reddit.frontpage': 'Reddit',
      'com.linkedin.android': 'LinkedIn',
      'com.pinterest': 'Pinterest',
      'com.discord': 'Discord',
      'com.slack': 'Slack',
      'com.google.android.apps.maps': 'Google Maps',
      'com.google.android.gm': 'Gmail',
      'com.google.android.apps.docs': 'Google Docs',
      'com.google.android.googlequicksearchbox': 'Google',
      'com.android.vending': 'Play Store',
      'com.android.settings': 'Settings',
      'com.android.camera': 'Camera',
      'com.sec.android.gallery3d': 'Gallery',
      'com.miui.gallery': 'Gallery',
      'com.miui.home': 'Home Screen',
      'com.sec.android.app.launcher': 'Home Screen',
      'com.huawei.android.launcher': 'Home Screen',
      'com.android.systemui': 'System UI',
      'com.spotify.music': 'Spotify',
      'com.netflix.mediaclient': 'Netflix',
      'com.amazon.mShop.android.shopping': 'Amazon',
      'com.alibaba.aliexpresshd': 'AliExpress',
      'com.tencent.mm': 'WeChat',
      'com.tencent.mobileqq': 'QQ',
      'com.eg.android.alipaygphone': 'Alipay',
      'cn.tydic.ethiopay': 'telebirr',
      'com.combanketh.mobilebanking': 'CBE Mobile',
      'com.ubercab': 'Uber',
      'com.booking': 'Booking',
      'com.openai.chatgpt': 'ChatGPT',
      'com.google.android.apps.bard': 'Gemini',
      'com.github.android': 'GitHub',
      'com.figma.mirror': 'Figma',
    };

    if (knownPackages.containsKey(lower)) return knownPackages[lower]!;

    // Fallback: extract the most meaningful segment from unknown package name.
    final parts = lower.split('.').where((p) => p.isNotEmpty).toList();
    const skipWords = {'com', 'org', 'net', 'io', 'app', 'android', 'apps', 'mobile', 'client', 'ui', 'lite', 'free', 'global', 'hd', 'cn', 'et'};
    final meaningful = parts.reversed.firstWhere(
      (p) => !skipWords.contains(p) && p.length >= 2,
      orElse: () => parts.isNotEmpty ? parts.last : pkg,
    );
    return _titleCase(meaningful.replaceAll('_', ' '));
  }

  static bool _looksLikePackageName(String token) {
    return RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(?:\.[a-zA-Z0-9_]+){2,}$').hasMatch(token);
  }

  static bool _looksLikeHexHash(String token) {
    final cleaned = token.replaceAll(RegExp(r'[\-_]'), '');
    return cleaned.length >= 8 &&
        RegExp(r'^[0-9a-fA-F]+$').hasMatch(cleaned) &&
        RegExp(r'[0-9]').hasMatch(cleaned);
  }

  static String? _matchAppKeyword(String lower) {
    const appKeywords = <String, String>{
      'youtube music': 'YouTube Music',
      'youtube': 'YouTube',
      'samsung internet': 'Samsung Internet',
      'sbrowser': 'Samsung Internet',
      'whatsapp': 'WhatsApp',
      'telegram': 'Telegram',
      'instagram': 'Instagram',
      'threads': 'Threads',
      'tiktok': 'TikTok',
      'facebook': 'Facebook',
      'messenger': 'Messenger',
      'snapchat': 'Snapchat',
      'linkedin': 'LinkedIn',
      'pinterest': 'Pinterest',
      'reddit': 'Reddit',
      'twitter': 'X / Twitter',
      'wechat': 'WeChat',
      'discord': 'Discord',
      'slack': 'Slack',
      'chrome': 'Chrome',
      'safari': 'Safari',
      'firefox': 'Firefox',
      'brave': 'Brave',
      'edge': 'Edge',
      'opera': 'Opera',
      'google maps': 'Google Maps',
      'maps': 'Google Maps',
      'spotify': 'Spotify',
      'netflix': 'Netflix',
      'chatgpt': 'ChatGPT',
      'gemini': 'Gemini',
      'vscode': 'VS Code',
      'github': 'GitHub',
      'figma': 'Figma',
      'amazon': 'Amazon',
      'aliexpress': 'AliExpress',
      'uber': 'Uber',
      'feres': 'Feres',
      'booking': 'Booking',
      'telebirr': 'telebirr',
      'cbe birr': 'CBE Birr',
      'cbe': 'CBE',
      'gmail': 'Gmail',
      'messages': 'Messages',
      'gallery': 'Gallery',
      'settings': 'Settings',
      'play store': 'Play Store',
      'notes': 'Notes',
      'terminal': 'Terminal',
      'ethiopian': 'Ethiopian App',
    };
    for (final entry in appKeywords.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return null;
  }

  /// Extracts Samsung "Captured from `<url>`" or XMP/EXIF URL metadata from image bytes.
  static String? extractEmbeddedUrl(
    Uint8List bytes, [
    Map<String, IfdTag> exifTags = const {},
  ]) {
    for (final key in ['EXIF UserComment', 'Image ImageDescription', 'Image XPComment']) {
      final val = exifTags[key]?.printable;
      if (val != null) {
        final hit = _urlRegex.firstMatch(val);
        if (hit != null) return hit.group(0);
      }
    }

    // Scan JPEG/PNG tail & header chunks (Samsung stores Captured_Web_Link / XMP URLs in SEF/XMP).
    final urlHit = _scanBytesForUrl(bytes);
    return urlHit;
  }

  static final RegExp _urlRegex = RegExp(
    r'https?://[a-zA-Z0-9\-._~:/?#\[\]@!$&()*+,;=%]+',
  );

  static String? _scanBytesForUrl(Uint8List bytes) {
    // Only scan bounded windows to stay fast on large camera JPEGs.
    final headLen = bytes.length < 48000 ? bytes.length : 48000;
    final headHit = _matchUrlInSlice(bytes, 0, headLen);
    if (headHit != null) return headHit;

    if (bytes.length > 48000) {
      final tailStart = bytes.length > 96000 ? bytes.length - 48000 : 48000;
      return _matchUrlInSlice(bytes, tailStart, bytes.length);
    }
    return null;
  }

  static String? _matchUrlInSlice(Uint8List bytes, int start, int end) {
    final slice = latin1.decode(bytes.sublist(start, end), allowInvalid: true);
    for (final match in _urlRegex.allMatches(slice)) {
      final url = match.group(0)!;
      final lower = url.toLowerCase();
      // Skip XML namespace / schema boilerplate URLs in XMP metadata.
      if (lower.contains('w3.org') ||
          lower.contains('ns.adobe.com') ||
          lower.contains('purl.org') ||
          lower.contains('iptc.org') ||
          lower.contains('iec.ch') ||
          lower.contains('schema.org')) {
        continue;
      }
      return url;
    }
    return null;
  }

  static String? _inferAppFromUrl(String? url) {
    if (url == null) return null;
    final lower = url.toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) return 'YouTube';
    if (lower.contains('instagram.com')) return 'Instagram';
    if (lower.contains('tiktok.com')) return 'TikTok';
    if (lower.contains('t.me') || lower.contains('telegram.org')) return 'Telegram';
    if (lower.contains('facebook.com') || lower.contains('fb.com')) return 'Facebook';
    if (lower.contains('twitter.com') || lower.contains('x.com')) return 'X / Twitter';
    if (lower.contains('reddit.com')) return 'Reddit';
    if (lower.contains('github.com')) return 'GitHub';
    return null;
  }

  static ScreenshotCategory classifyCategory({
    required String filename,
    String? sourceApp,
    String? sourceUrl,
    bool hasGps = false,
  }) {
    final text = '$filename ${sourceApp ?? ''} ${sourceUrl ?? ''}'.toLowerCase();
    if (_matchesAny(text, ['receipt', 'invoice', 'payment', 'telebirr', 'cbe', 'bank', 'bill', 'pay', 'alipay'])) {
      return ScreenshotCategory.receipts;
    }
    if (_matchesAny(text, ['ticket', 'flight', 'boarding', 'ethiopian', 'booking', 'hotel', 'pass'])) {
      return ScreenshotCategory.tickets;
    }
    if (_matchesAny(text, ['map', 'location', 'route', 'uber', 'ride', 'feres', 'gps'])) {
      return ScreenshotCategory.maps;
    }
    if (_matchesAny(text, ['whatsapp', 'telegram', 'slack', 'discord', 'chat', 'message', 'sms', 'wechat', 'messenger'])) {
      return ScreenshotCategory.chats;
    }
    if (_matchesAny(text, ['code', 'vscode', 'github', 'terminal', 'error', 'doc', 'flutter', 'api', 'chatgpt'])) {
      return ScreenshotCategory.code;
    }
    if (_matchesAny(text, ['figma', 'dribbble', 'design', 'palette', 'wireframe', 'mockup', 'pinterest'])) {
      return ScreenshotCategory.design;
    }
    if (_matchesAny(text, ['shop', 'amazon', 'aliexpress', 'cart', 'order', 'store', 'product', 'buy'])) {
      return ScreenshotCategory.shopping;
    }
    if (_matchesAny(text, ['instagram', 'tiktok', 'twitter', 'youtube', 'reddit', 'facebook', 'snapchat', 'threads', 'linkedin', 'social'])) {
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

  static List<String> _autoTags(
    String? app,
    ScreenshotCategory category,
    bool hasGps,
    bool isScreenshot,
  ) {
    final tags = <String>[];
    if (isScreenshot) tags.add('screenshot');
    if (category != ScreenshotCategory.unsorted) {
      tags.add(category.slug);
    }
    if (app != null && app.isNotEmpty) {
      tags.add(app.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'));
    }
    if (hasGps) tags.add('geotagged');
    return tags;
  }

  /// Produces a clean card title (e.g. "YouTube" instead of "Screenshot 20261218 081944 YouTube").
  static String buildDisplayTitle({
    required String filename,
    String? sourceApp,
    required bool isScreenshot,
  }) {
    if (isScreenshot && sourceApp != null && sourceApp.trim().isNotEmpty) {
      return sourceApp.trim();
    }
    final base = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;
    final cleaned = base
        .replaceAll(RegExp(r'^(Screenshots?|SmartSelect|ScrollCapture)[_\-\s]*\d{4}[_\-]?\d{2}[_\-]?\d{2}[_\-\s]*\d{2}[_\-]?\d{2}[_\-]?\d{2}', caseSensitive: false), '')
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .trim();
    if (cleaned.length >= 3 && !_looksLikeHexHash(cleaned)) {
      return _titleCase(cleaned);
    }
    if (isScreenshot) return 'Screenshot';
    if (sourceApp != null && sourceApp.isNotEmpty) return sourceApp;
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
    final lower = software.toLowerCase();
    if (lower.contains('android')) return 'Android System';
    if (lower.contains('ios')) return 'iOS Capture';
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
    this.isScreenshot = false,
  });

  final DateTime? dateTime;
  final String? app;
  final String? deviceHint;
  final bool isScreenshot;
}

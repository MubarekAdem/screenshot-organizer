import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_orgnaizer/main.dart';
import 'package:photo_orgnaizer/models/screenshot_item.dart';
import 'package:photo_orgnaizer/services/metadata_parser.dart';
import 'package:photo_orgnaizer/services/organizer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MetadataParser', () {
    test('parses user Samsung One UI screenshot format', () {
      final info = MetadataParser.parseFilename(
        'Screenshot_20261218_081944_YouTube.jpg',
      );
      expect(info.dateTime, DateTime(2026, 12, 18, 8, 19, 44));
      expect(info.app, 'YouTube');
      expect(info.deviceHint, 'Samsung One UI');
      expect(info.isScreenshot, isTrue);
    });

    test('parses Samsung multi-word, duplicate, and SmartSelect formats', () {
      final internet = MetadataParser.parseFilename(
        'Screenshot_20261218_081944_Samsung Internet(1).jpg',
      );
      expect(internet.app, 'Samsung Internet');
      expect(internet.deviceHint, 'Samsung One UI');

      final smart = MetadataParser.parseFilename(
        'SmartSelect_20261218_091500_Chrome.jpg',
      );
      expect(smart.dateTime, DateTime(2026, 12, 18, 9, 15, 0));
      expect(smart.app, 'Chrome');
      expect(smart.deviceHint, 'Samsung One UI');

      final customApp = MetadataParser.parseFilename(
        'Screenshot_20261218_093000_Zemen Bank.jpg',
      );
      expect(customApp.app, 'Zemen Bank');
    });

    test('parses Xiaomi / Redmi / POCO HyperOS package-name format', () {
      final yt = MetadataParser.parseFilename(
        'Screenshot_2026-12-18-08-19-44-123_com.google.android.youtube.jpg',
      );
      expect(yt.dateTime, DateTime(2026, 12, 18, 8, 19, 44));
      expect(yt.app, 'YouTube');
      expect(yt.deviceHint, 'Xiaomi / Redmi / POCO');

      final tiktok = MetadataParser.parseFilename(
        'Screenshot_2026-12-18-21-04-11-908_com.zhiliaoapp.musically.png',
      );
      expect(tiktok.app, 'TikTok');
    });

    test('parses Huawei/Honor package format & ignores OPPO/Realme hex hashes', () {
      final huawei = MetadataParser.parseFilename(
        'Screenshot_20261218_081944_org.telegram.messenger.jpg',
      );
      expect(huawei.app, 'Telegram');
      expect(huawei.deviceHint, 'Huawei / Honor');

      final oppo = MetadataParser.parseFilename(
        'Screenshot_2026-12-18-08-19-44-12_3f4a5b6c7d8e9f.jpg',
      );
      expect(oppo.dateTime, DateTime(2026, 12, 18, 8, 19, 44));
      expect(oppo.app, isNull);
      expect(oppo.deviceHint, 'OPPO / Realme / OnePlus');
    });

    test('parses Vivo, Tecno/Infinix, and macOS/iOS formats', () {
      final vivo = MetadataParser.parseFilename(
        'Screenshot_2026_1218_081944.jpg',
      );
      expect(vivo.dateTime, DateTime(2026, 12, 18, 8, 19, 44));
      expect(vivo.deviceHint, 'Vivo / iQOO');

      final tecno = MetadataParser.parseFilename(
        'Screenshot_20261218-081944_1.png',
      );
      expect(tecno.dateTime, DateTime(2026, 12, 18, 8, 19, 44));
      expect(tecno.isScreenshot, isTrue);

      final mac = MetadataParser.parseFilename(
        'Screenshot 2026-12-25 at 4.05.41 PM_VSCode.png',
      );
      expect(mac.dateTime, DateTime(2026, 12, 25, 16, 5, 41));
      expect(mac.app, 'VS Code');
      expect(mac.deviceHint, 'iOS / macOS');
    });

    test('classifies receipts and tickets automatically', () {
      expect(
        MetadataParser.classifyCategory(
          filename: 'telebirr_receipt_01.png',
          sourceApp: 'telebirr',
        ),
        ScreenshotCategory.receipts,
      );
      expect(
        MetadataParser.classifyCategory(
          filename: 'boarding_pass_ET500.jpg',
        ),
        ScreenshotCategory.tickets,
      );
    });
  });

  group('NamingTemplate & GeoLocation', () {
    test('generates standardized metadata filename', () {
      final item = ScreenshotItem(
        id: 't1',
        originalFilename: 'IMG_001.png',
        displayTitle: 'Coffee',
        takenAt: DateTime(2026, 12, 26, 9, 42, 18),
        timestampSource: TimestampSource.exifOriginal,
        fileSizeBytes: 102400,
        format: 'PNG',
        fileExtension: 'png',
        width: 1290,
        height: 2796,
        category: ScreenshotCategory.receipts,
        location: const GeoLocation(
          placeName: 'Bole, Addis Ababa',
          city: 'Addis Ababa',
          country: 'ET',
          latitude: 8.9974,
          longitude: 38.7868,
        ),
        sourceApp: 'telebirr',
        deviceModel: 'Pixel 9 Pro',
      );

      const tpl = NamingTemplate(includeDevice: true);
      expect(
        tpl.generateFilename(item),
        '2026-12-26_09-42-18_Addis-Ababa_telebirr_Pixel-9-Pro_receipts.png',
      );
      expect(item.location!.decimalString, '8.9974, 38.7868');
      expect(item.location!.dmsString, contains('N'));
      expect(item.location!.dmsString, contains('E'));
    });
  });

  testWidgets('App loads samples, navigates tabs, and opens metadata detail',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = OrganizerController();
    await controller.initialize();

    await tester.pumpWidget(ScreenshotOrganizerApp(controller: controller));
    await tester.pumpAndSettle();

    // Timeline renders sample gallery items
    expect(find.text('Gallery'), findsWidgets);
    expect(find.text('Tomoca Coffee Receipt'), findsOneWidget);

    // Search filters accurately
    await tester.enterText(find.byType(TextField).first, 'ET 500');
    await tester.pumpAndSettle();
    expect(find.text('ET 500 Boarding Pass'), findsOneWidget);
    expect(find.text('Tomoca Coffee Receipt'), findsNothing);

    // Clear search & open Detail screen
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomoca Coffee Receipt'));
    await tester.pumpAndSettle();
    expect(find.text('Screenshot Metadata'), findsOneWidget);
    expect(find.text('Metadata Filename'), findsOneWidget);
    expect(find.text('Where Taken'), findsOneWidget);

    // Navigate back and switch to Places & Organize
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Places'));
    await tester.pumpAndSettle();
    expect(find.text('Bole Medhanialem, Addis Ababa'), findsOneWidget);

    await tester.tap(find.text('Organize'));
    await tester.pumpAndSettle();
    expect(find.text('Smart Metadata Naming Rule'), findsOneWidget);

    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Export Metadata Catalog (JSON)'), findsOneWidget);
  });
}

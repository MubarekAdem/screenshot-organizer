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
    test('parses Android compact screenshot filename and app name', () {
      final info = MetadataParser.parseFilename(
        'Screenshot_20261226-094218_Chrome.png',
      );
      expect(info.dateTime, DateTime(2026, 12, 26, 9, 42, 18));
      expect(info.app, 'Chrome');
      expect(info.deviceHint, 'Android Screenshot');
    });

    test('parses macOS screenshot filename with PM time', () {
      final info = MetadataParser.parseFilename(
        'Screenshot 2026-12-25 at 4.05.41 PM_VSCode.png',
      );
      expect(info.dateTime, DateTime(2026, 12, 25, 16, 5, 41));
      expect(info.app, 'VS Code');
      expect(info.deviceHint, 'macOS / Desktop');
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

    // Timeline renders sample screenshots
    expect(find.text('Screenshots'), findsOneWidget);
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

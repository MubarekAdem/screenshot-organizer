import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/organizer_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = OrganizerController();
  controller.initialize();
  runApp(ScreenshotOrganizerApp(controller: controller));
}

class ScreenshotOrganizerApp extends StatelessWidget {
  const ScreenshotOrganizerApp({super.key, required this.controller});

  final OrganizerController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Screenshot Organizer',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: controller.themeMode,
          home: HomeShell(controller: controller),
        );
      },
    );
  }
}

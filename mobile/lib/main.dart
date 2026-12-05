import 'package:kitaab/core/crash/error_handlers.dart';
import 'package:kitaab/core/design_system/font_licenses.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/features/app_start/application/app_startup.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  registerFontLicenses();
  applyDefaultMemoryLimits();
  binding.addObserver(MemoryPressureObserver());

  // Every failure before the first frame ends on the error screen
  // (app_startup.dart).
  await startApp(StartupServices.production());
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled fonts' SIL Open Font Licenses to the app's licenses page
/// (assets/fonts/README.md). The OFL requires the license to travel with the
/// fonts.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (package, file) in const [
      ('Inter', 'assets/fonts/Inter-OFL.txt'),
      ('Noto Nastaliq Urdu', 'assets/fonts/NotoNastaliqUrdu-OFL.txt'),
      ('Noto Naskh Arabic', 'assets/fonts/NotoNaskhArabic-OFL.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        package,
      ], await rootBundle.loadString(file));
    }
  });
}

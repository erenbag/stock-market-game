import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// The picture of the office at [level]; the last one is kept above that.
String officeAsset(int level) => switch (level) {
      <= 1 => 'assets/office/home_desk.png',
      2 => 'assets/office/small_office.png',
      _ => 'assets/office/big_office.png',
    };

String officeName(AppLocalizations l10n, int level) => switch (level) {
      <= 1 => l10n.officeNameHome,
      2 => l10n.officeNameSmall,
      _ => l10n.officeNameBig,
    };

/// The office at [level]. Decoration: its name is written beside it.
class OfficePicture extends StatelessWidget {
  const OfficePicture({super.key, required this.level, required this.fit});

  final int level;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.asset(
        officeAsset(level),
        fit: fit,
        excludeFromSemantics: true,
        // The old office stays until the new one is loaded.
        gaplessPlayback: true,
        // Until small_office.png and big_office.png are in assets/office/ the
        // home desk stands in for them. Then delete this errorBuilder and its
        // test in office_test.dart.
        errorBuilder: (context, _, _) => Image.asset(officeAsset(1),
            fit: fit, excludeFromSemantics: true),
      );
}

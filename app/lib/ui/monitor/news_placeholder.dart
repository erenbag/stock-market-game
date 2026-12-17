import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

class NewsPlaceholder extends StatelessWidget {
  const NewsPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Text(AppLocalizations.of(context)!.newsComingSoon,
            style: AppText.body),
      );
}

import '../../l10n/app_localizations.dart';

/// The title of [level]. A level above the last title keeps that one.
String levelName(AppLocalizations l10n, int level) => switch (level) {
      <= 1 => l10n.levelNameIntern,
      2 => l10n.levelNameInvestor,
      _ => l10n.levelNameExpert,
    };

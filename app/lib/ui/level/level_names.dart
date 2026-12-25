import '../../domain/level_rules.dart';
import '../../l10n/app_localizations.dart';

/// The title of [level]. A level above the last title keeps that one.
String levelName(AppLocalizations l10n, int level) => switch (level) {
      <= 1 => l10n.levelNameIntern,
      2 => l10n.levelNameInvestor,
      _ => l10n.levelNameExpert,
    };

/// What [feature] is called where locked or unlocked tools are listed.
String featureName(AppLocalizations l10n, Feature feature) =>
    switch (feature) {
      Feature.stopLoss => l10n.toolStopLoss,
      Feature.sectorFund => l10n.toolSectorFund,
      Feature.candleChart => l10n.toolCandleChart,
      Feature.indicators => l10n.toolIndicators,
      Feature.valuation => l10n.toolValuation,
    };

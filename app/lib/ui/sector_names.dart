import '../data/schema.dart';
import '../l10n/app_localizations.dart';

/// The name of a sector; its id if [universe] or the app does not know it.
String sectorName(AppLocalizations l10n, Universe universe, String sectorId) =>
    switch (universe.sectors
        .where((s) => s.id == sectorId)
        .firstOrNull
        ?.nameKey) {
      'sector_tech' => l10n.sectorTech,
      'sector_energy' => l10n.sectorEnergy,
      'sector_food' => l10n.sectorFood,
      'sector_transport' => l10n.sectorTransport,
      'sector_health' => l10n.sectorHealth,
      _ => sectorId,
    };

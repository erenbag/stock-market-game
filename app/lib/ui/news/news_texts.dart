import '../../app_scope.dart' show ToLocal;
import '../../data/schema.dart';
import '../../domain/money.dart';
import '../../domain/news_feed.dart';
import '../../domain/trade_math.dart' show changeBp;
import '../../l10n/app_localizations.dart';
import '../sector_names.dart';
import '../widgets/change_label.dart';
import '../widgets/local_time.dart';

/// What [item] says at [nowMs]. [spoken] is for screen readers, which cannot
/// read the arrows.
///
/// What this version of the app does not know, a template or a company or
/// sector that is not in [u], gets a general text.
String newsText(AppLocalizations l10n, Universe u, FeedItem item, String locale,
    ToLocal toLocal,
    {required int nowMs, bool spoken = false}) {
  final FeedItem(:companyId, :sectorId) = item;
  if (companyId != null) {
    final company = companyOf(u, companyId);
    final text = company == null
        ? null
        : switch (item.kind) {
            FeedKind.earnings =>
              _earnings(l10n, company.name, item, locale, spoken: spoken),
            FeedKind.dividend => _dividend(
                l10n, company.name, item, locale, toLocal,
                nowMs: nowMs),
            _ => _companyTemplate(l10n, item.templateId)?.call(company.name),
          };
    return text ?? l10n.newsUnknownCompany(company?.name ?? companyId);
  }
  if (sectorId != null) {
    final name = sectorName(l10n, u, sectorId);
    final isKnown = u.sectors.any((s) => s.id == sectorId);
    final template = isKnown ? _sectorTemplate(l10n, item.templateId) : null;
    return template?.call(name) ?? l10n.newsUnknownSector(name);
  }
  return l10n.newsUnknown;
}

/// What sort of news it is. Never whether it is good or bad.
String newsLabel(AppLocalizations l10n, FeedKind kind) => switch (kind) {
      FeedKind.fundamental => l10n.newsKindFundamental,
      FeedKind.major => l10n.newsKindMajor,
      FeedKind.longTerm => l10n.newsKindLongTerm,
      FeedKind.rumor => l10n.newsKindRumor,
      FeedKind.rumorConfirmed => l10n.newsKindRumorConfirmed,
      FeedKind.rumorDenied => l10n.newsKindRumorDenied,
      FeedKind.sector => l10n.newsKindSector,
      FeedKind.earnings => l10n.newsKindEarnings,
      FeedKind.dividend => l10n.newsKindDividend,
      FeedKind.unknown => l10n.newsKindUnknown,
    };

Company? companyOf(Universe u, String id) =>
    u.companies.where((c) => c.id == id).firstOrNull;

/// The change is left out when there is no percentage of it: after a week
/// without a profit, or for a loss.
String _earnings(
    AppLocalizations l10n, String company, FeedItem item, String locale,
    {required bool spoken}) {
  final net = item.netIncomeKurus!;
  final previous = item.previousNetIncomeKurus;
  if (net < 0) {
    return l10n.newsEarningsLoss(company,
        l10n.newsMillionsTl(formatMillionsTl(net, locale).replaceFirst('-', '')));
  }
  final amount = l10n.newsMillionsTl(formatMillionsTl(net, locale));
  final bp = previous == null ? null : changeBp(net, previous);
  if (bp == null) return l10n.newsEarnings(company, amount);
  return l10n.newsEarningsCompared(company, amount,
      spoken ? changeSemantics(l10n, bp, locale) : changeText(bp, locale));
}

String _dividend(AppLocalizations l10n, String company, FeedItem item,
    String locale, ToLocal toLocal,
    {required int nowMs}) {
  final amount = l10n.moneyTl(formatKurus(item.amountPerShareKurus!, locale));
  final time = formatDayTime(toLocal(item.exMs!), locale);
  return nowMs < item.exMs!
      ? l10n.newsDividend(company, amount, time)
      : l10n.newsDividendPast(company, amount, time);
}

// The ids are those of news_templates_v2.json in the engine; a test compares
// them.

String Function(String)? _companyTemplate(AppLocalizations l10n, String? id) =>
    switch (id) {
      'contract_win' => l10n.newsContractWin,
      'new_product' => l10n.newsNewProduct,
      'cost_cut' => l10n.newsCostCut,
      'export_deal' => l10n.newsExportDeal,
      'factory_fire' => l10n.newsFactoryFire,
      'lawsuit_lost' => l10n.newsLawsuitLost,
      'recall' => l10n.newsRecall,
      'supplier_problem' => l10n.newsSupplierProblem,
      'rumor_takeover' => l10n.newsRumorTakeover,
      'rumor_big_order' => l10n.newsRumorBigOrder,
      'rumor_new_invention' => l10n.newsRumorNewInvention,
      'rumor_record_sales' => l10n.newsRumorRecordSales,
      'rumor_ceo_leaving' => l10n.newsRumorCeoLeaving,
      'rumor_debt_trouble' => l10n.newsRumorDebtTrouble,
      'rumor_factory_stop' => l10n.newsRumorFactoryStop,
      'rumor_lost_client' => l10n.newsRumorLostClient,
      'accounting_scandal' => l10n.newsAccountingScandal,
      'license_revoked' => l10n.newsLicenseRevoked,
      'merger_offer' => l10n.newsMergerOffer,
      'breakthrough' => l10n.newsBreakthrough,
      'new_factory' => l10n.newsNewFactory,
      'research_program' => l10n.newsResearchProgram,
      'strong_rival' => l10n.newsStrongRival,
      'aging_products' => l10n.newsAgingProducts,
      'rumor_confirmed_company' => l10n.newsRumorConfirmedCompany,
      'rumor_confirmed_documents' => l10n.newsRumorConfirmedDocuments,
      'rumor_denied_company' => l10n.newsRumorDeniedCompany,
      'rumor_denied_source' => l10n.newsRumorDeniedSource,
      _ => null,
    };

String Function(String)? _sectorTemplate(AppLocalizations l10n, String? id) =>
    switch (id) {
      'sector_boom' => l10n.newsSectorBoom,
      'sector_support' => l10n.newsSectorSupport,
      'sector_slump' => l10n.newsSectorSlump,
      'sector_rule' => l10n.newsSectorRule,
      _ => null,
    };

import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/lesson.dart';
import '../../domain/level_rules.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../education/lesson_popup.dart';
import '../fund/fund_screen.dart';
import '../level/lock_note.dart';
import '../theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/local_time.dart';
import 'instrument_row.dart';

/// Every fund with its last daily price, in `universe.json` order.
class FundList extends StatelessWidget {
  const FundList({super.key, required this.ticker});

  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final level = AppScope.accountOf(context).progress?.level;
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ticker]),
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final playback = controller.playback;
        if (snapshot == null || playback == null) {
          return controller.status == MarketStatus.loading
              ? const LoadingState()
              : const EmptyState();
        }
        final stale = controller.status == MarketStatus.stale;
        final now = controller.nowMs();
        final locale = Localizations.localeOf(context).toLanguageTag();
        final funds = snapshot.universe.funds;
        final list = ListView.builder(
          itemCount: funds.length + 1,
          itemBuilder: (context, i) {
            if (i == funds.length) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                    l10n.fundDailyNote(
                        localClock(context, MarketPlayback.nextNavMs(now))),
                    style: AppText.caption),
              );
            }
            final fund = funds[i];
            final nav = playback.navAt(fund.id, now);
            final row = InstrumentRow(
              id: fund.id,
              name: fund.name,
              caption: '${fund.id} · ${l10n.fundRisk('${fund.risk}')}',
              captionSemantics: l10n.fundRiskSemantics('${fund.risk}'),
              value: nav == null ? null : formatNav(nav, locale),
              bp: playback.navChangeBp(fund.id, now),
              lock: level != null && fundLocked(fund.kind, level)
                  ? lockUntil(l10n, Feature.sectorFund)
                  : null,
              onOpen: () => Navigator.pushNamed(context, FundScreen.routeName,
                  arguments: fund.id),
            );
            // Stale rows keep their last prices, dimmed.
            return stale ? Opacity(opacity: 0.7, child: row) : row;
          },
        );
        return LessonCue(trigger: LessonTrigger.fundList, child: list);
      },
    );
  }
}

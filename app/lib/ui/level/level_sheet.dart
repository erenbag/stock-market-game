import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/ledger/progress_store.dart';
import '../../data/lesson_loader.dart';
import '../../domain/account.dart';
import '../../domain/lesson.dart';
import '../../domain/level_condition.dart';
import '../../domain/level_rules.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/portfolio_view.dart';
import '../../domain/ticker.dart';
import '../../l10n/app_localizations.dart';
import '../app_shell.dart';
import '../education/education_screen.dart' show lessonCount;
import '../monitor/portfolio_tab.dart' show currentPortfolio;
import '../office/office_picture.dart';
import '../theme.dart';
import '../trade/sheet_frame.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/local_time.dart';
import 'level_names.dart';
import 'tool_list.dart';

/// Frames 26 and 26b: the player's level, and every condition of the next one
/// with how far it is. Does nothing while the level is unknown.
Future<void> showLevelSheet(BuildContext context) async {
  if (AppScope.accountOf(context).progress == null) return;
  await showAppSheet(context, (_) => const _LevelSheet());
}

class _LevelSheet extends StatefulWidget {
  const _LevelSheet();

  @override
  State<_LevelSheet> createState() => _LevelSheetState();
}

class _LevelSheetState extends State<_LevelSheet> {
  Ticker? _ticker;

  /// The language and the level of [_titles].
  (String, int)? _titlesFor;

  /// Of the lessons that are left, by id; empty while loading.
  Map<String, String> _titles = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticker ??= Ticker(nowMs: AppScope.of(context).nowMs)..start();
    final progress = AppScope.accountOf(context).progress;
    if (progress == null || progress.nextRule == null) return;
    final wanted =
        (Localizations.localeOf(context).languageCode, progress.level);
    if (wanted == _titlesFor) return;
    _titlesFor = wanted;
    unawaited(_loadTitles(wanted, _lessonsLeft(progress)));
  }

  Future<void> _loadTitles(
      (String, int) wanted, List<LessonInfo> lessons) async {
    final titles = await LessonLoader(DefaultAssetBundle.of(context))
        .titles(lessons, wanted.$1);
    if (mounted && wanted == _titlesFor) setState(() => _titles = titles);
  }

  static List<LessonInfo> _lessonsLeft(ProgressState progress) => [
        for (final lesson in lessonCatalog)
          if (lesson.level == progress.level &&
              !progress.lessonsDone.containsKey(lesson.id))
            lesson,
      ];

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = AppScope.accountOf(context).progress;
    if (progress == null) return const SizedBox.shrink();
    final level = progress.level;
    final title = l10n.learnLevelName('$level', levelName(l10n, level));
    final rule = progress.nextRule;
    if (rule == null) {
      return SheetFrame(
        title: title,
        input: [
          Text(officeName(l10n, level), style: _muted),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.levelHighest, style: AppText.rowTitle),
                const SizedBox(height: 4),
                Text(l10n.levelForGood, style: _muted),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        details: [ToolList(l10n.levelTools, above: 1, level: level)],
        button: _button(l10n.levelOk, () => Navigator.of(context).pop()),
      );
    }
    return ListenableBuilder(
      listenable: _ticker!,
      builder: (context, _) => SheetFrame(
        title: title,
        input: [
          Text(
              l10n.levelNext(
                  levelName(l10n, rule.level), officeName(l10n, rule.level)),
              style: _muted),
        ],
        details: [
          for (final (i, condition) in rule.conditions.indexed)
            ...switch (condition) {
              PortfolioHold() =>
                _portfolio(condition, progress.next?.conditions[i]),
              LessonsDone() => [_lessons(progress)],
            },
          for (final (i, condition) in rule.conditions.indexed)
            if (condition is PortfolioHold &&
                progress.next?.conditions[i].metMs == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                    l10n.levelResetNote(formatLimit(condition.maxStockBp,
                        Localizations.localeOf(context).toLanguageTag())),
                    style: AppText.caption),
              ),
        ],
        button: _button(l10n.levelToLessons,
            () => AppShell.openLessons(Navigator.of(context))),
      ),
    );
  }

  static final _muted = AppText.body.copyWith(color: AppColors.textMuted);

  Widget _button(String label, VoidCallback onPressed) => FilledButton(
        onPressed: onPressed,
        style: orderButtonStyle(AppColors.accent),
        child:
            Text(label, style: tradeButtonText, textAlign: TextAlign.center),
      );

  /// The value and the share are those of now, the days those of the last
  /// evaluation: [done] is null until the first one. Once the condition is met
  /// the value and the share no longer matter.
  List<Widget> _portfolio(PortfolioHold condition, ConditionProgress? done) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);

    final isMet = done?.metMs != null;
    final days = '${condition.holdDays}';
    final limit = formatLimit(condition.maxStockBp, locale);
    final start = controller.account?.startingCashKurus;
    final target = start == null ? null : targetTotalKurus(condition, start);
    final view = currentPortfolio(market, controller);
    final total = view?.totalKurus;
    final hasTarget = total != null &&
        start != null &&
        reachesTarget(condition, total, start);
    final shareBp = total == null || total <= 0
        ? null
        : stockShareBp(condition, _largestStock(view!), total);
    final isSpread = shareBp != null && shareBp <= condition.maxStockBp;

    return [
      _ConditionRow(
        label: l10n.levelTarget,
        value: l10n.levelTargetValue(total == null ? '—' : money(total),
            target == null ? '—' : money(target)),
        part: total == null || target == null ? 0 : total / target,
        isMet: isMet || hasTarget,
        note: isMet
            ? l10n.levelHeld(days)
            : total == null || target == null
                ? l10n.levelTargetUnknown
                : hasTarget
                    ? l10n.levelTargetMet
                    : l10n.levelTargetLeft(money(target - total)),
      ),
      _ConditionRow(
        label: l10n.levelDays,
        value: l10n.levelDaysCount(done == null ? '—' : '${done.heldDays}', days),
        part: (done?.heldDays ?? 0) / condition.holdDays,
        isMet: isMet,
        note: isMet
            ? l10n.levelHeldForGood
            : l10n.levelDaysNote(localClock(
                context, MarketPlayback.nextNavMs(market.nowMs()))),
      ),
      _ConditionRow(
        label: l10n.levelShare,
        value: shareBp == null ? '—' : formatShare(shareBp, locale),
        part: (shareBp ?? 0) / condition.maxStockBp,
        isMet: isMet || isSpread,
        isOver: shareBp != null && !isSpread,
        note: isMet
            ? l10n.levelHeld(days)
            : isSpread
                ? l10n.levelShareMet(limit)
                : l10n.levelShareLimit(limit),
      ),
    ];
  }

  static int _largestStock(PortfolioView view) => [
        for (final line in view.lines)
          if (line.position.kind == InstrumentKind.stock) line.valueKurus ?? 0,
      ].fold(0, max);

  Widget _lessons(ProgressState progress) {
    final l10n = AppLocalizations.of(context)!;
    final lessons = lessonCatalog.where((l) => l.level == progress.level);
    final left = _lessonsLeft(progress);
    final titles = [for (final lesson in left) ?_titles[lesson.id]];
    return _ConditionRow(
      label: l10n.levelLessons('${progress.level}'),
      value: lessonCount(l10n, progress.level, progress),
      part: lessons.isEmpty ? 1 : 1 - left.length / lessons.length,
      isMet: left.isEmpty,
      note: left.isEmpty
          ? l10n.levelLessonsMet
          : titles.isEmpty
              ? null
              : l10n.levelLessonsLeft(titles.join(', ')),
    );
  }
}

/// One condition: a tick or a circle, its value, a bar and what it means.
class _ConditionRow extends StatelessWidget {
  const _ConditionRow({
    required this.label,
    required this.value,
    required this.part,
    required this.isMet,
    this.isOver = false,
    required this.note,
  });

  final String label;
  final String value;

  /// How much of the bar is filled; more than 1 is all of it.
  final double part;
  final bool isMet;

  /// Whether a limit is exceeded.
  final bool isOver;

  /// Says in words what the tick says.
  final String? note;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.surface2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(isMet ? Icons.check : Icons.circle_outlined,
                  color: isMet ? AppColors.up : AppColors.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(label,
                            style: AppText.body
                                .copyWith(fontWeight: FontWeight.w500)),
                        Text(value, style: AppText.body),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: part.clamp(0, 1).toDouble(),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                        backgroundColor: AppColors.bg,
                        color: isMet
                            ? AppColors.up
                            : isOver
                                ? AppColors.warning
                                : AppColors.accent,
                      ),
                    ),
                    if (note case final note?) ...[
                      const SizedBox(height: 4),
                      Text(note, style: AppText.caption),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

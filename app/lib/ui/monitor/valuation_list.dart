import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/market_snapshot.dart';
import '../../domain/lesson.dart';
import '../../domain/level_rules.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/valuation.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../education/lesson_popup.dart';
import '../level/level_sheet.dart';
import '../level/lock_note.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/empty_state.dart';
import '../widgets/whole_text.dart';

/// Frames 30e and 33: price, P/E and P/B of every stock, sorted by the heading
/// that was tapped. It says nothing about what is cheap.
class ValuationList extends StatefulWidget {
  const ValuationList({super.key, required this.ticker});

  final Listenable ticker;

  @override
  State<ValuationList> createState() => _ValuationListState();
}

class _ValuationListState extends State<ValuationList> {
  ValueColumn _column = ValueColumn.name;
  bool _descending = false;

  void _sortBy(ValueColumn column) => setState(() {
        _descending = column == _column && !_descending;
        _column = column;
      });

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final locked =
        isLocked(AppScope.accountOf(context).progress, Feature.valuation);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, widget.ticker]),
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final playback = controller.playback;
        if (snapshot == null || playback == null) {
          return controller.status == MarketStatus.loading
              ? const LoadingState()
              : const EmptyState();
        }
        if (locked) return const _LockedTable();
        return LessonCue(
          trigger: LessonTrigger.valuationTable,
          child: _table(
              context,
              _rows(snapshot, playback,
                  now: controller.nowMs(),
                  reportsUntil: controller.checkedNowMs()),
              controller.status == MarketStatus.stale),
        );
      },
    );
  }

  /// The prices are those of the other screens at [now]. A report is news, so
  /// it counts from when the news list may show it.
  List<ValueRow> _rows(MarketSnapshot snapshot, MarketPlayback playback,
          {required int now, required int reportsUntil}) =>
      sortValueRows([
        for (final company in snapshot.universe.companies)
          switch (playback.priceAt(company.id, now)) {
            final price => (
                company: company,
                priceKurus: price,
                ratios: price == null
                    ? const Valuation()
                    : valuationAt(snapshot, company, price, reportsUntil),
              ),
          },
      ], _column, descending: _descending);

  Widget _table(BuildContext context, List<ValueRow> rows, bool stale) {
    final l10n = AppLocalizations.of(context)!;
    final large = isLargeText(context);
    final head = [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(l10n.valuationNote,
            semanticsLabel: l10n.valuationNoteSemantics,
            style: AppText.caption),
      ),
      _heading(l10n, large: large),
    ];
    final list = ListView.builder(
      itemCount: rows.length + (large ? head.length : 0),
      itemBuilder: (context, i) {
        // Large headings would leave too little room for the rows.
        if (large && i < head.length) return head[i];
        final row = _ValueRowTile(rows[large ? i - head.length : i]);
        // Stale rows keep their last prices, dimmed.
        return stale ? Opacity(opacity: 0.7, child: row) : row;
      },
    );
    if (large) return list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...head, Expanded(child: list)],
    );
  }

  Widget _heading(AppLocalizations l10n, {required bool large}) {
    Widget cell(ValueColumn column) => _HeadingCell(
          key: ValueKey('value-${column.name}'),
          label: _columnName(l10n, column),
          descending: column == _column ? _descending : null,
          atEnd: !large && column != ValueColumn.name,
          onTap: () => _sortBy(column),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.surface2)),
      ),
      child: large
          ? Wrap(
              spacing: 20,
              children: [for (final c in ValueColumn.values) cell(c)],
            )
          : Row(
              children: [
                Expanded(child: cell(ValueColumn.name)),
                for (final c in _numberColumns)
                  SizedBox(width: _columnWidth, child: cell(c)),
              ],
            ),
    );
  }
}

const double _columnWidth = 64;
const _numberColumns = [ValueColumn.price, ValueColumn.pe, ValueColumn.pb];

String _columnName(AppLocalizations l10n, ValueColumn column) =>
    switch (column) {
      ValueColumn.name => l10n.valuationName,
      ValueColumn.price => l10n.valuationPrice,
      ValueColumn.pe => l10n.valuationPe,
      ValueColumn.pb => l10n.valuationPb,
    };

/// Sorts by its column; an arrow tells which one it is and which way.
class _HeadingCell extends StatelessWidget {
  const _HeadingCell({
    super.key,
    required this.label,
    required this.descending,
    required this.atEnd,
    required this.onTap,
  });

  final String label;

  /// Null when the table is sorted by another column.
  final bool? descending;
  final bool atEnd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (text, spoken) = switch (descending) {
      null => (label, label),
      false => ('$label ▲', l10n.valuationAscending(label)),
      true => ('$label ▼', l10n.valuationDescending(label)),
    };
    return Semantics(
      container: true,
      button: true,
      label: spoken,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            alignment: atEnd
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            // Shrinks when it does not fit above its column.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: WholeText(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: descending == null
                      ? AppColors.textMuted
                      : AppColors.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen readers hear one sentence.
class _ValueRowTile extends StatelessWidget {
  _ValueRowTile(this.row) : super(key: ValueKey('value-row-${row.company.id}'));

  final ValueRow row;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final company = row.company;
    String? text(ValueColumn column) => switch (column) {
          ValueColumn.name => company.name,
          ValueColumn.price => switch (row.priceKurus) {
              final kurus? => formatKurus(kurus, locale),
              null => null,
            },
          ValueColumn.pe => _ratio(row.ratios.peX100, locale),
          ValueColumn.pb => _ratio(row.ratios.pbX100, locale),
        };
    final large = isLargeText(context);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: _spoken(l10n, text),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: large ? 12 : 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.surface2)),
        ),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(company.name, style: AppText.rowTitle),
                  Wrap(
                    spacing: 16,
                    children: [
                      for (final c in _numberColumns)
                        WholeText('${_columnName(l10n, c)} ${text(c) ?? '—'}',
                            style: AppText.body),
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(company.name, style: AppText.rowTitle),
                        Text(company.id, style: AppText.caption),
                      ],
                    ),
                  ),
                  for (final c in _numberColumns)
                    SizedBox(
                      width: _columnWidth,
                      // A long number shrinks instead of being cut.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(text(c) ?? '—', style: AppText.body),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  String _spoken(AppLocalizations l10n, String? Function(ValueColumn) text) {
    final pe = text(ValueColumn.pe) ?? l10n.notCalculable;
    final pb = text(ValueColumn.pb) ?? l10n.notCalculable;
    return switch (text(ValueColumn.price)) {
      final price? => l10n.valuationRowSemantics(row.company.name, price, pe, pb),
      null => l10n.valuationRowNoPriceSemantics(row.company.name, pe, pb),
    };
  }

  static String? _ratio(int? x100, String locale) =>
      x100 == null ? null : formatRatio(x100, locale);
}

/// Frame 30e.
class _LockedTable extends StatelessWidget {
  const _LockedTable();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
      child: Column(
        children: [
          const Icon(Icons.lock_outline, size: 48, color: AppColors.textMuted),
          const SizedBox(height: 12),
          Text(l10n.valuationLocked('${requiredLevel(Feature.valuation)}'),
              style: AppText.title, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          WholeText(l10n.valuationLockedBody,
              style: AppText.body, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          DialogButton(
            l10n.lockConditions,
            onPressed: () => showLevelSheet(context),
            background: AppColors.accent,
            foreground: AppColors.onWarning,
            padding: 24,
          ),
        ],
      ),
    );
  }
}

/// Price to earnings and price to book from published values. Nothing is
/// traded at them.
library;

import '../data/market_snapshot.dart';
import '../data/schema.dart';
import 'turkish_order.dart';

/// Both ratios times 100, rounded half up; null when it cannot be told.
class Valuation {
  const Valuation({this.peX100, this.pbX100});

  /// Price times shares over the net income of a year, taken as the last 4
  /// weekly reports times 13. Null with fewer reports, when they sum to a loss
  /// or to nothing, and when the result does not fit int64.
  final int? peX100;

  /// Price over the book value per share of the latest report. Null without a
  /// report, when that value is 0, and when the result does not fit int64.
  final int? pbX100;
}

const int _reportsUsed = 4;
const int _periodsPerYear = 13;

/// The ratios of [company] at [priceKurus]. Reports after [nowMs] do not count:
/// the published files reach into the future.
///
/// The last 4 reports are taken by time. A missing week is not noticed: an
/// older report takes its place.
Valuation valuationAt(
    MarketSnapshot s, Company company, int priceKurus, int nowMs) {
  final reports = [
    for (final e in s.corporate.earnings)
      if (e.companyId == company.id && e.timeMs <= nowMs) e,
  ]..sort((a, b) => b.timeMs.compareTo(a.timeMs));
  if (reports.isEmpty) return const Valuation();

  final price = BigInt.from(priceKurus);
  int? pe;
  if (reports.length >= _reportsUsed) {
    var net = BigInt.zero;
    for (final report in reports.take(_reportsUsed)) {
      net += BigInt.from(report.netIncomeKurus);
    }
    if (net > BigInt.zero) {
      pe = _ratioX100(price * BigInt.from(company.sharesOutstanding),
          net * BigInt.from(_periodsPerYear));
    }
  }
  final book = reports.first.bookValuePerShareKurus;
  return Valuation(
    peX100: pe,
    pbX100: book > 0 ? _ratioX100(price, BigInt.from(book)) : null,
  );
}

/// [num] / [den] times 100, rounded half up, for [num] >= 0 and [den] > 0.
int? _ratioX100(BigInt num, BigInt den) {
  final value = (num * BigInt.from(200) + den) ~/ (den * BigInt.two);
  return value.isValidInt ? value.toInt() : null;
}

/// A company in the value table; a null is written as a dash.
typedef ValueRow = ({Company company, int? priceKurus, Valuation ratios});

enum ValueColumn { name, price, pe, pb }

/// [rows] by [column]. What has no value there comes last in both directions,
/// and equal values are in the order of the names.
List<ValueRow> sortValueRows(List<ValueRow> rows, ValueColumn column,
    {bool descending = false}) {
  int byName(ValueRow a, ValueRow b) =>
      compareTurkish(a.company.name, b.company.name);
  int? value(ValueRow row) => switch (column) {
        ValueColumn.name => null,
        ValueColumn.price => row.priceKurus,
        ValueColumn.pe => row.ratios.peX100,
        ValueColumn.pb => row.ratios.pbX100,
      };
  final sign = descending ? -1 : 1;
  return [...rows]..sort((a, b) {
      if (column == ValueColumn.name) return sign * byName(a, b);
      final (x, y) = (value(a), value(b));
      if (x == null && y != null) return 1;
      if (x != null && y == null) return -1;
      final order = x == null || y == null ? 0 : sign * x.compareTo(y);
      return order != 0 ? order : byName(a, b);
    });
}

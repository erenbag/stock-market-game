/// Read-only checks of the ledger's invariants (docs/veri-modeli.md section 5).
library;

import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

import '../../config/game_config.g.dart';
import '../../domain/account.dart';
import '../../domain/trade_math.dart';
import 'ledger_database.dart';

/// The audits that are plain SQL; every row they return is a finding. The text
/// is that of the document; schema_test.dart compares them.
const Map<String, String> auditQueries = {
  // Running balance.
  'A-1': '''
SELECT id FROM (SELECT id, balance_after_kurus,
                       SUM(amount_kurus) OVER (ORDER BY id) AS running FROM cash_ledger)
WHERE balance_after_kurus <> running''',
  // Negative cash.
  'A-2': '''
SELECT id FROM cash_ledger WHERE balance_after_kurus < 0''',
  // Positions vs trades.
  'A-3': '''
WITH t AS (SELECT instrument_id, SUM(CASE side WHEN 'buy' THEN qty ELSE -qty END) AS q
           FROM trades GROUP BY instrument_id)
SELECT t.instrument_id FROM t LEFT JOIN positions p ON p.instrument_id = t.instrument_id
WHERE COALESCE(p.qty, 0) <> t.q
UNION
SELECT p.instrument_id FROM positions p LEFT JOIN t ON t.instrument_id = p.instrument_id
WHERE p.qty <> COALESCE(t.q, 0)''',
  // Quantity never negative in trade order.
  'A-4': '''
SELECT id FROM (SELECT id, SUM(CASE side WHEN 'buy' THEN qty ELSE -qty END)
                       OVER (PARTITION BY instrument_id ORDER BY id) AS q FROM trades)
WHERE q < 0''',
  // Each trade has its cash rows, with its amounts and time.
  'A-5': '''
SELECT t.id FROM trades t
WHERE (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = t.side) <> 1
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = 'commission')
      <> (t.commission_kurus > 0)
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id)
      <> 1 + (t.commission_kurus > 0)
UNION ALL
SELECT t.id FROM cash_ledger l JOIN trades t ON t.id = l.trade_id
WHERE l.time_ms <> t.time_ms
   OR l.amount_kurus IS NOT CASE
        WHEN l.kind = 'buy'  AND t.side = 'buy'  THEN -t.gross_kurus
        WHEN l.kind = 'sell' AND t.side = 'sell' THEN  t.gross_kurus
        WHEN l.kind = 'commission'               THEN -t.commission_kurus
      END''',
  // Dangling references.
  'A-6': '''
SELECT "table", rowid, parent FROM pragma_foreign_key_check''',
  // Duplicate orders.
  'A-7': '''
SELECT client_order_id FROM trades GROUP BY client_order_id HAVING COUNT(*) > 1''',
  // Dividends, stop orders and fund orders consistent with ledger and trades.
  'A-8': '''
SELECT 'payout', p.id FROM dividend_payouts p
WHERE (p.status = 'paid') <> EXISTS (SELECT 1 FROM cash_ledger l WHERE l.dividend_id = p.id)
UNION ALL
SELECT 'stop', s.id FROM stop_orders s
WHERE (s.status = 'triggered') <> EXISTS (SELECT 1 FROM trades t WHERE t.stop_order_id = s.id)
UNION ALL
SELECT 'fund', f.id FROM fund_orders f
WHERE (f.status = 'filled') <> EXISTS (SELECT 1 FROM trades t WHERE t.fund_order_id = f.id)
UNION ALL
SELECT 'stop_match', s.id FROM trades t JOIN stop_orders s ON s.id = t.stop_order_id
WHERE s.closed_ms IS NOT t.time_ms OR s.instrument_id <> t.instrument_id OR t.side <> 'sell'
   OR t.qty > s.qty OR t.price_kurus > s.trigger_price_kurus OR t.time_ms <= s.created_ms
   OR t.client_order_id <> 'stop:' || s.id
UNION ALL
SELECT 'fund_match', o.id FROM trades t JOIN fund_orders o ON o.id = t.fund_order_id
WHERE o.closed_ms IS NOT t.time_ms OR o.fund_id <> t.instrument_id OR o.side <> t.side
   OR (o.side = 'buy' AND t.gross_kurus <> o.amount_kurus) OR (o.side = 'sell' AND t.qty <> o.qty)
   OR t.time_ms <= o.created_ms OR t.client_order_id <> 'fund:' || o.id
UNION ALL
SELECT 'payout_match', p.id FROM cash_ledger l JOIN dividend_payouts p ON p.id = l.dividend_id
WHERE l.amount_kurus <> p.amount_kurus OR l.time_ms <> p.ex_ms
UNION ALL
SELECT 'reversal_match', l.id FROM cash_ledger l JOIN cash_ledger r ON r.id = l.reverses_id
WHERE r.kind <> 'dividend' OR l.amount_kurus <> -r.amount_kurus
UNION ALL
SELECT 'payout_qty', p.id FROM dividend_payouts p
WHERE p.qty_held <> (SELECT COALESCE(SUM(CASE t.side WHEN 'buy' THEN t.qty ELSE -t.qty END), 0)
                     FROM trades t WHERE t.instrument_id = p.company_id AND t.time_ms < p.ex_ms)''',
  // Time order.
  'A-9': '''
SELECT id FROM (SELECT id, time_ms, LAG(time_ms) OVER (ORDER BY id) AS prev FROM cash_ledger)
WHERE time_ms < prev''',
  // Initial row.
  'A-10': '''
SELECT 1 WHERE (SELECT COUNT(*) FROM meta) <> 1
   OR (SELECT kind FROM cash_ledger ORDER BY id LIMIT 1) IS NOT 'initial'
   OR (SELECT COUNT(*) FROM cash_ledger WHERE kind = 'initial') <> 1
   OR (SELECT amount_kurus FROM cash_ledger WHERE kind = 'initial')
      IS NOT (SELECT starting_cash_kurus FROM meta)''',
  // The cursor exists and is not behind the ledger or a payout.
  'A-11': '''
SELECT 1 WHERE (SELECT COUNT(*) FROM market_cursor) <> 1
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(time_ms) FROM cash_ledger)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(ex_ms) FROM dividend_payouts)''',
  // Pending fund orders are covered by cash and by held units.
  'A-12': '''
SELECT 'cash' WHERE
  (SELECT COALESCE(SUM(amount_kurus + (amount_kurus * :commission_ppm + 500000) / 1000000), 0)
   FROM fund_orders WHERE status = 'pending' AND side = 'buy')
  > COALESCE((SELECT balance_after_kurus FROM cash_ledger ORDER BY id DESC LIMIT 1), 0)
UNION ALL
SELECT o.fund_id FROM fund_orders o LEFT JOIN positions p ON p.instrument_id = o.fund_id
WHERE o.status = 'pending' AND o.side = 'sell'
GROUP BY o.fund_id HAVING SUM(o.qty) > COALESCE(MAX(p.qty), 0)''',
  // The level follows its events; no progress is ahead of the cursor.
  'A-14': '''
SELECT 'level' WHERE (SELECT level FROM progress) IS NOT 1 + (SELECT COUNT(*) FROM level_events)
UNION ALL
SELECT 'event' FROM (SELECT level, attained_ms, ROW_NUMBER() OVER (ORDER BY level) AS n,
                            LAG(attained_ms) OVER (ORDER BY level) AS prev FROM level_events)
WHERE level <> n + 1 OR attained_ms < prev
UNION ALL
SELECT 'time' WHERE (SELECT applied_ms FROM market_cursor) < (SELECT MAX(attained_ms) FROM level_events)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(completed_ms) FROM lesson_progress)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(seen_ms) FROM lesson_popups)''',
};

/// Returns the codes of the audits that found something, `A-1` to `A-14` in
/// order; empty for a healthy ledger. Changes nothing.
///
/// An audit whose SQL fails with the generic `SQLITE_ERROR` (1), such as a sum
/// outside int64, is a finding: the statement could not cope with the data.
/// Every other SQLite code (`SQLITE_CORRUPT`, `SQLITE_IOERR`, `SQLITE_NOTADB`,
/// ...) says that the database itself cannot be read, and is thrown.
///
/// [commissionPpm] is the rate pending fund buys are reserved with (A-12).
Future<List<String>> runAudit(
  LedgerDatabase db, {
  int commissionPpm = GameConfig.commissionPpm,
}) {
  // One transaction, so that no write lands between two audits.
  return db.transaction(() async {
    final findings = <String>[];
    for (final MapEntry(key: code, value: sql) in auditQueries.entries) {
      // The only one that is not SQL has its place in the order too.
      if (code == 'A-14' && !await _positionsMatchReplay(db)) {
        findings.add('A-13');
      }
      try {
        final rows = await db.customSelect(sql, variables: [
          if (sql.contains(':commission_ppm')) Variable.withInt(commissionPpm),
        ]).get();
        if (rows.isNotEmpty) findings.add(code);
      } catch (error) {
        final cause = ledgerErrorCause(error);
        if (cause is! SqliteException || cause.resultCode != _sqliteError) {
          rethrow;
        }
        findings.add(code);
      }
    }
    return findings;
  });
}

/// Whether SQLite finds the file of [db] intact and [runAudit] finds nothing.
/// Throws if the ledger cannot be read. A ledger without its starting state is
/// not sound.
Future<bool> isLedgerSound(LedgerDatabase db) async {
  final rows = await db.customSelect('PRAGMA integrity_check').get();
  return rows.length == 1 &&
      rows.single.data.values.single == 'ok' &&
      (await runAudit(db)).isEmpty;
}

const _sqliteError = 1;

/// A-13: replays all trades and compares quantity, cost and kind with
/// `positions`. In Dart, so that the rounding rule exists only once.
Future<bool> _positionsMatchReplay(LedgerDatabase db) async {
  final replayed = <String, ({String kind, int qty, int cost})>{};
  final trades = await db
      .customSelect('SELECT instrument_id, instrument_kind, side, qty, '
          'gross_kurus, commission_kurus FROM trades ORDER BY id')
      .get();
  for (final trade in trades) {
    final id = trade.read<String>('instrument_id');
    final kind = trade.read<String>('instrument_kind');
    final qty = trade.read<int>('qty');
    final held = replayed[id] ?? (kind: kind, qty: 0, cost: 0);
    if (held.kind != kind || qty <= 0) return false;
    if (trade.read<String>('side') == TradeSide.buy.dbName) {
      final paid =
          trade.read<int>('gross_kurus') + trade.read<int>('commission_kurus');
      final next = (kind: kind, qty: held.qty + qty, cost: held.cost + paid);
      // The terms are not negative, so a negative sum has left int64.
      if (paid < 0 || next.qty < 0 || next.cost < 0) return false;
      replayed[id] = next;
    } else {
      if (qty > held.qty) return false;
      final removed = removedCostKurus(held.cost, qty, held.qty);
      replayed[id] =
          (kind: kind, qty: held.qty - qty, cost: held.cost - removed);
    }
  }

  final positions = await db
      .customSelect('SELECT instrument_id, instrument_kind, qty, '
          'cost_basis_kurus FROM positions')
      .get();
  for (final row in positions) {
    final kind = row.read<String>('instrument_kind');
    // An instrument that was never traded may only have an empty row.
    final expected = replayed.remove(row.read<String>('instrument_id')) ??
        (kind: kind, qty: 0, cost: 0);
    final actual = (
      kind: kind,
      qty: row.read<int>('qty'),
      cost: row.read<int>('cost_basis_kurus'),
    );
    if (actual != expected) return false;
  }
  // What is left was traded but has no row.
  return replayed.isEmpty;
}

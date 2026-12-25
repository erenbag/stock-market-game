/// The program that crash_test.dart kills. It imports no Flutter library, so
/// that it can be compiled to a plain executable.
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/ledger_store.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';

import 'hand_snapshot.dart';

/// 2027-01-01 12:00:00 UTC, the first tick of [crashMarket].
const crashStartMs = 1798804800000;

/// One day of ticks at 42.10.
final crashMarket = handSnapshot(windows: [
  TickWindow(
      startMs: crashStartMs,
      stepMs: 10000,
      prices: {'C1': List.filled(8640, 4210)}),
]);

/// Opens the ledger [args]`[0]` the way the app does and writes orders until
/// it is killed. The ids of the orders start with [args]`[1]`.
///
/// Every order has its number and these lines on stdout, each one flushed
/// before the next step: `begin`; `wrote k` after the k-th write of the
/// transaction; `commit` just before it is committed; `done <id>` after the
/// store returned.
Future<void> main(List<String> args) async {
  final db = await LedgerDatabase.open(File(args[0]));
  final store = LedgerStore(db);
  // Far more than the test waits for; a forgotten process ends by itself.
  for (var order = 1; order <= 100; order++) {
    final account = await store.load();
    final id = '${args[1]}-$order';
    await _say('$order begin');
    final result = await db.runWithInterceptor(
        () => _nextOrder(store, account, id),
        interceptor: _Reporter(order));
    if (result is! OrderDone && result is! StopPlaced) {
      throw StateError('order $id: $result');
    }
    await _say('$order done $id');
  }
  await _say('finished');
  await db.close();
}

/// Buy 10, place a stop, sell everything (which cancels the stop), and
/// again, from wherever the last process was killed.
Future<OrderResult> _nextOrder(
    LedgerStore store, AccountState account, String id) {
  // One tick later than the last order, so that the cursor moves too.
  final now = account.cursorMs + 10000;
  final held = account.position('C1')?.qty ?? 0;
  if (held > 0 && account.activeStops.isEmpty) {
    return store.placeStop(
        clientOrderId: id,
        companyId: 'C1',
        qty: 1,
        triggerKurus: 1000,
        snapshot: crashMarket,
        nowMs: now);
  }
  return store.tradeStock(
      clientOrderId: id,
      companyId: 'C1',
      side: held == 0 ? TradeSide.buy : TradeSide.sell,
      qty: held == 0 ? 10 : held,
      snapshot: crashMarket,
      nowMs: now);
}

Future<void> _say(String line) {
  stdout.writeln(line);
  return stdout.flush();
}

/// Reports the writes of one order and waits a little after each, which gives
/// the test time to kill the process there.
class _Reporter extends QueryInterceptor {
  _Reporter(this.order);

  final int order;
  var _writes = 0;

  Future<T> _write<T>(Future<T> result) async {
    final value = await result;
    await _say('$order wrote ${++_writes}');
    await Future<void>.delayed(const Duration(milliseconds: 25));
    return value;
  }

  @override
  Future<int> runInsert(
          QueryExecutor executor, String statement, List<Object?> args) =>
      _write(super.runInsert(executor, statement, args));

  @override
  Future<int> runUpdate(
          QueryExecutor executor, String statement, List<Object?> args) =>
      _write(super.runUpdate(executor, statement, args));

  /// `INSERT` and `UPDATE` with `RETURNING` arrive here too.
  @override
  Future<List<Map<String, Object?>>> runSelect(
      QueryExecutor executor, String statement, List<Object?> args) {
    final result = super.runSelect(executor, statement, args);
    return statement.startsWith('SELECT') ? result : _write(result);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    await _say('$order commit');
    await super.commitTransaction(inner);
  }
}

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/domain/lesson.dart';

/// Market time of the first run in ledger tests.
const ledgerStartMs = 1000;

/// An in-memory ledger that is closed at teardown.
///
/// It is initialised at [marketMs] and raised to [level] unless [marketMs] is
/// null. The audit runs before closing and must report nothing; pass [audit]
/// false for a test that corrupts the ledger or never initialises it.
Future<LedgerDatabase> openMemoryLedger({
  int? marketMs = ledgerStartMs,
  int level = 1,
  bool audit = true,
}) async {
  _silenceMultipleDatabaseWarning();
  final db = LedgerDatabase(NativeDatabase.memory());
  _closeAtTeardown(db, audit: audit && marketMs != null);
  if (marketMs != null) {
    await db.ensureInitialized(marketMs: marketMs);
    await raiseLevel(db, level);
  }
  return db;
}

/// Gives the player every level up to [level] at the time of the cursor,
/// without the conditions for it.
Future<void> raiseLevel(LedgerDatabase db, int level) =>
    db.transaction(() async {
      final now = await db.value('SELECT level FROM progress') as int;
      for (var next = now + 1; next <= level; next++) {
        await db.run('INSERT INTO level_events SELECT $next, applied_ms '
            'FROM market_cursor; UPDATE progress SET level = $next');
      }
    });

/// A ledger whose player starts at [startLevel], for tests of tools that are
/// locked at first. With [popupsSeen] no lesson pop-up is offered any more, and
/// without [levelUpSeen] the window for [startLevel] is still to come. With
/// [tourSeen] neither the first tour nor the guest warning comes.
class LeveledLedger extends LedgerDatabase {
  LeveledLedger(super.executor,
      {this.startLevel = 3,
      this.popupsSeen = false,
      this.levelUpSeen = true,
      this.tourSeen = true});

  final int startLevel;
  final bool popupsSeen;
  final bool levelUpSeen;
  final bool tourSeen;

  @override
  Future<void> ensureInitialized({required int marketMs}) =>
      transaction(() async {
        await super.ensureInitialized(marketMs: marketMs);
        await raiseLevel(this, startLevel);
        if (levelUpSeen && startLevel > 1) {
          await run("INSERT INTO settings VALUES ('level_shown', '$startLevel')");
        }
        if (tourSeen) {
          await run("INSERT INTO settings VALUES ('tour_done', '1'), "
              "('guest_warned', '1')");
        }
        if (!popupsSeen) return;
        for (final lesson in lessonCatalog) {
          await run("INSERT INTO lesson_popups SELECT '${lesson.id}', "
              'applied_ms FROM market_cursor');
        }
      });
}

/// A ledger file in its own temporary directory, for tests that reopen it.
class TempLedger {
  TempLedger._(this._dir);

  /// The file does not exist yet. The directory is deleted at teardown.
  factory TempLedger.create() {
    _silenceMultipleDatabaseWarning();
    final dir = Directory.systemTemp.createTempSync('ledger_test_');
    // Teardowns run last to first, so every database is closed before this:
    // Windows cannot delete an open file.
    addTearDown(() => dir.deleteSync(recursive: true));
    return TempLedger._(dir);
  }

  final Directory _dir;

  File get file => File(p.join(_dir.path, 'ledger.sqlite'));

  /// Opens the file the way the app does; see [openMemoryLedger] for [audit].
  Future<LedgerDatabase> open({bool audit = true}) async {
    final db = await LedgerDatabase.open(file);
    await db.openAudit; // it may delete a backup
    _closeAtTeardown(db, audit: audit);
    return db;
  }
}

/// A ledger file that cannot be moved.
class StuckFile extends Fake implements File {
  StuckFile(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  Directory get parent => _file.parent;

  @override
  Future<File> rename(String newPath) =>
      throw FileSystemException('stuck', path);
}

/// drift warns about a second open database; tests have many separate ones.
void _silenceMultipleDatabaseWarning() =>
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

final _closed = Expando<bool>();

void _closeAtTeardown(LedgerDatabase db, {required bool audit}) {
  addTearDown(() async {
    if (_closed[db] ?? false) return;
    try {
      if (audit) expect(await runAudit(db), isEmpty, reason: 'ledger audit');
    } finally {
      await db.close();
    }
  });
}

/// An SQL error whose message contains [code], from this or another isolate.
Matcher throwsSql(String code) => throwsA(
      predicate<Object>((e) => '$e'.contains(code), 'SQL error with "$code"'),
    );

extension RawLedger on LedgerDatabase {
  /// Closes the database before teardown, for example to reopen its file.
  Future<void> closeNow() {
    _closed[this] = true;
    return close();
  }

  Future<List<Map<String, Object?>>> rows(String sql,
      [List<Object> args = const []]) async {
    final result = await customSelect(sql,
        variables: [for (final arg in args) Variable(arg)]).get();
    return [for (final row in result) row.data];
  }

  /// The only column of the only row.
  Future<Object?> value(String sql, [List<Object> args = const []]) async =>
      (await rows(sql, args)).single.values.single;

  /// Runs `;`-separated statements that contain no `;` themselves.
  Future<void> run(String script) async {
    for (final sql in script.split(';')) {
      if (sql.trim().isNotEmpty) await customStatement(sql);
    }
  }
}

/// Adds one of everything to a ledger initialised at [ledgerStartMs]; the
/// audit stays clean. The balance ends at 9 964 042 kurus at time 5000.
///
/// - trade 1: buy 10 C1 at 42.10
/// - trade 2, fund order 1: buy F1 for 100.00 TL at NAV 3.0000
/// - payouts 1 (paid, 2.50 TL) and 2 (skipped) of C1
/// - trade 3, stop order 1: sell 4 C1 at 39.90
/// - open: stop order 2 (6 C1), fund orders 2 (buy, 500.00 TL) and 3 (sell 1 F1)
Future<void> seedLedger(LedgerDatabase db) => db.transaction(() => db.run('''
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source)
  VALUES (1, 'user-1', 2000, 'stock', 'C1', 'buy', 10, 4210, 42100, 42, 'user');
INSERT INTO cash_ledger (id, time_ms, kind, amount_kurus, balance_after_kurus, trade_id)
  VALUES (2, 2000, 'buy', -42100, 9957900, 1), (3, 2000, 'commission', -42, 9957858, 1);
INSERT INTO positions VALUES ('C1', 'stock', 10, 42142);

INSERT INTO fund_orders VALUES (1, 'fund-order-1', 'F1', 'buy', 10000, NULL, 'pending', 2500, NULL);
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, nav_e4, gross_kurus, commission_kurus, source, fund_order_id)
  VALUES (2, 'fund:1', 3000, 'fund', 'F1', 'buy', 33333333, 30000, 10000, 10, 'user', 1);
INSERT INTO cash_ledger (id, time_ms, kind, amount_kurus, balance_after_kurus, trade_id)
  VALUES (4, 3000, 'buy', -10000, 9947858, 2), (5, 3000, 'commission', -10, 9947848, 2);
INSERT INTO positions VALUES ('F1', 'fund', 33333333, 10010);
UPDATE fund_orders SET status = 'filled', closed_ms = 3000 WHERE id = 1;

INSERT INTO dividend_payouts VALUES (1, 'C1', 4000, 'paid', 10, 25, 250);
INSERT INTO cash_ledger (id, time_ms, kind, amount_kurus, balance_after_kurus, dividend_id)
  VALUES (6, 4000, 'dividend', 250, 9948098, 1);
INSERT INTO dividend_payouts VALUES (2, 'C1', 4500, 'skipped', 10, 0, 0);

INSERT INTO stop_orders VALUES (1, 'stop-order-1', 'C1', 4, 4000, 'active', 4600, NULL);
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source, stop_order_id)
  VALUES (3, 'stop:1', 5000, 'stock', 'C1', 'sell', 4, 3990, 15960, 16, 'stop_loss', 1);
INSERT INTO cash_ledger (id, time_ms, kind, amount_kurus, balance_after_kurus, trade_id)
  VALUES (7, 5000, 'sell', 15960, 9964058, 3), (8, 5000, 'commission', -16, 9964042, 3);
UPDATE positions SET qty = 6, cost_basis_kurus = 25285 WHERE instrument_id = 'C1';
UPDATE stop_orders SET status = 'triggered', closed_ms = 5000 WHERE id = 1;

INSERT INTO stop_orders VALUES (2, 'stop-order-2', 'C1', 6, 3500, 'active', 6000, NULL);
INSERT INTO fund_orders VALUES (2, 'fund-order-2', 'F1', 'buy', 50000, NULL, 'pending', 6000, NULL);
INSERT INTO fund_orders VALUES (3, 'fund-order-3', 'F1', 'sell', NULL, 1000000, 'pending', 6000, NULL);
UPDATE market_cursor SET applied_ms = 6000;
'''));

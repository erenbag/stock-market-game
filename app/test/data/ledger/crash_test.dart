import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_store.dart';
import 'package:stockgame/domain/account.dart';

import '../../support/crash_writer.dart' show crashMarket, crashStartMs;
import '../../support/ledger_harness.dart';

/// Where each round kills the writer: at the first line with this text of this
/// order or a later one, and how many microseconds after it. A buy makes 5
/// writes, a sale of everything 6 and a stop order 2.
const _moments = [
  (2, 'wrote 1', 0), // the cursor
  (2, 'wrote 2', 0), // the trade or the stop order
  (2, 'wrote 3', 0), // its cash row
  (3, 'wrote 4', 0), // the commission
  (2, 'wrote 5', 0), // the position
  (4, 'wrote 6', 0), // the cancelled stop order
  (2, 'commit', 0),
  (3, 'commit', 0),
  (4, 'commit', 200),
  (3, 'commit', 500),
  (2, 'commit', 1000),
  (4, 'commit', 2000),
  (3, 'begin', 0),
  (3, 'wrote 1', 3000),
  (4, 'wrote 2', 3000),
  (5, 'wrote 3', 3000),
  (5, 'wrote 4', 3000),
  (3, 'wrote 5', 3000),
  (6, 'wrote 3', 0),
  (6, 'wrote 6', 0),
];

/// Starts a process that does not outlive the test. Its teardown runs before
/// that of a directory made earlier, which cannot be deleted while in use.
Future<Process> _start(String executable, List<String> arguments) async {
  final process = await Process.start(executable, arguments);
  addTearDown(() async {
    process.kill(ProcessSignal.sigkill); // does nothing if it has ended
    await process.exitCode;
  });
  return process;
}

/// Compiles the writer for this machine. `dart build cli` also runs the build
/// hook of `sqlite3`, so the executable has the same SQLite as the tests.
Future<String> _buildWriter(Directory out) async {
  final sdk = p.join(
      Platform.environment['FLUTTER_ROOT']!, 'bin', 'cache', 'dart-sdk');
  final exe = Platform.isWindows ? '.exe' : '';
  final build = await _start(p.join(sdk, 'bin', 'dart$exe'), [
    'build', 'cli', //
    '--target', 'test/support/crash_writer.dart',
    '--output', out.path,
  ]);
  final output = await Future.wait([
    build.stdout.transform(utf8.decoder).join(),
    build.stderr.transform(utf8.decoder).join(),
  ]);
  expect(await build.exitCode, 0, reason: output.join('\n'));
  return p.join(out.path, 'bundle', 'bin', 'crash_writer$exe');
}

void main() {
  test('T-02 killed_process_mid_trade_keeps_invariants', () async {
    final out = Directory.systemTemp.createTempSync('crash_writer_');
    addTearDown(() => out.deleteSync(recursive: true));
    final writer = await _buildWriter(out);

    final temp = TempLedger.create();
    final first = await temp.open();
    await first.ensureInitialized(marketMs: crashStartMs);
    await raiseLevel(first, 2); // the writer places stop orders
    await first.closeNow();

    final expected = <String>{}; // ids of all orders that must be there
    var insideTransaction = 0;
    var whileCommitting = 0;
    for (final (round, (order, text, delayUs)) in _moments.indexed) {
      final why = 'round $round: $text of order $order';
      final process = await _start(writer, [temp.file.path, 'r$round']);
      final errors = process.stderr.transform(utf8.decoder).join();
      final lines = <String>[];
      var killed = false;
      await for (final line in process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        lines.add(line);
        final space = line.indexOf(' ');
        if (killed ||
            space < 0 ||
            int.parse(line.substring(0, space)) < order ||
            line.substring(space + 1) != text) {
          continue;
        }
        final watch = Stopwatch()..start();
        while (watch.elapsedMicroseconds < delayUs) {}
        // TerminateProcess on Windows, SIGKILL elsewhere: no cleanup runs.
        killed = process.kill(ProcessSignal.sigkill);
      }
      await process.exitCode;
      expect(killed, isTrue, reason: '$why, ${await errors}');
      expect(lines, isNot(contains('finished')), reason: why);

      final acknowledged = {
        for (final line in lines)
          if (line.contains(' done ')) line.split(' ').last,
      };
      expect(acknowledged, isNotEmpty, reason: why);
      expected.addAll(acknowledged);
      final [inFlight, last, ...] = lines.last.split(' ');
      if (last == 'wrote') insideTransaction++;

      final db = await temp.open();
      expect(await runAudit(db), isEmpty, reason: why);
      final stored = {
        for (final row in await db.rows('SELECT client_order_id AS id '
            'FROM trades UNION ALL SELECT client_order_id FROM stop_orders'))
          row['id']! as String,
      };
      if (last == 'commit') {
        whileCommitting++;
        // All of the order or nothing of it; the audit saw to the "all".
        if (stored.contains('r$round-$inFlight')) {
          expected.add('r$round-$inFlight');
        }
      }
      expect(stored, expected, reason: why);

      final store = LedgerStore(db);
      final next = await store.tradeStock(
          clientOrderId: 'after-$round',
          companyId: 'C1',
          side: TradeSide.buy,
          qty: 1,
          snapshot: crashMarket,
          nowMs: (await store.load()).cursorMs + 10000);
      expect(next, isA<OrderDone>(), reason: why);
      expected.add('after-$round');
      await db.closeNow();
    }

    // The process was killed with work in flight, not between two orders. 13
    // moments are inside a transaction and 6 at its commit; the process may get
    // a step further before it dies.
    expect(insideTransaction, greaterThanOrEqualTo(8));
    expect(insideTransaction + whileCommitting, greaterThanOrEqualTo(12));
  }, timeout: const Timeout(Duration(minutes: 5)));
}

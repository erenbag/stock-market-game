/// The audit that decides whether the backup of a migration may go
/// (docs/veri-modeli.md section 8).
library;

import 'dart:isolate';

import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ledger_database.dart';

/// [runAudit], or what a test runs in its place.
typedef LedgerAudit = Future<List<String>> Function(LedgerDatabase db);

/// The audits that found something. It has only their [codes], so that it can
/// go to the device log.
class LedgerAuditFindings implements Exception {
  const LedgerAuditFindings(this.codes);

  final List<String> codes;

  @override
  String toString() => 'LedgerAuditFindings($codes)';
}

/// Runs [audit] on an in-memory copy of the ledger at [path], which has schema
/// [version], and returns what is wrong: null, [LedgerAuditFindings], or the
/// error of an audit that failed, without values. Never throws.
///
/// All of it happens on an isolate of its own. [copied] gets a message when the
/// copy is complete; the file is not used after that, so it may be written,
/// closed or deleted. There is no message if copying fails.
Future<Object?> auditLedgerCopy(
    String path, int version, LedgerAudit audit, SendPort copied) async {
  try {
    return await Isolate.run(() async {
      try {
        final memory = await _copyToMemory(path);
        copied.send(null);
        final db = _LedgerCopy(NativeDatabase.opened(memory), version);
        try {
          final codes = await audit(db);
          return codes.isEmpty ? null : LedgerAuditFindings(codes);
        } finally {
          await db.close();
        }
      } on Object catch (error) {
        return ledgerErrorForLog(error);
      }
    });
  } on Object catch (error) {
    // The isolate could not start, or its error could not be sent.
    return ledgerErrorForLog(error);
  }
}

/// Reads through SQLite, so the write-ahead log is included.
Future<Database> _copyToMemory(String path) async {
  final memory = sqlite3.openInMemory();
  try {
    final file = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      await file.backup(memory, nPage: -1).drain<void>(); // in one step
    } finally {
      file.close();
    }
    return memory;
  } on Object {
    memory.close();
    rethrow;
  }
}

/// The copy has the version of the ledger that was opened, which a test may
/// have made a later one.
class _LedgerCopy extends LedgerDatabase {
  _LedgerCopy(super.executor, this.schemaVersion);

  @override
  final int schemaVersion;
}

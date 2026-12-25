import 'package:drift/drift.dart';

/// Calls [onStatement] before each statement without a result that runs in a
/// transaction, those of a migration included; what it throws takes the place
/// of the statement.
class StatementHook extends QueryInterceptor {
  StatementHook(this.onStatement);

  final void Function(String sql) onStatement;

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      super.ensureOpen(executor, _HookedUser(user, this));

  @override
  Future<void> runCustom(
      QueryExecutor executor, String statement, List<Object?> args) {
    if (executor is TransactionExecutor) onStatement(statement);
    return super.runCustom(executor, statement, args);
  }
}

/// Migrations run on an executor of their own, which drift does not intercept.
class _HookedUser implements QueryExecutorUser {
  _HookedUser(this._user, this._hook);

  final QueryExecutorUser _user;
  final StatementHook _hook;

  @override
  int get schemaVersion => _user.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      _user.beforeOpen(executor.interceptWith(_hook), details);
}

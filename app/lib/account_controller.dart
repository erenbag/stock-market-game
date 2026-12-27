import 'dart:async';
import 'dart:io' show FileSystemException;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'data/ledger/audit.dart';
import 'data/ledger/ledger_archive.dart';
import 'data/ledger/ledger_carry.dart';
import 'data/ledger/ledger_database.dart';
import 'data/ledger/ledger_store.dart';
import 'data/ledger/progress_store.dart';
import 'data/market_snapshot.dart';
import 'domain/account.dart';
import 'domain/away_summary.dart';
import 'domain/catch_up_result.dart';
import 'domain/market_events.dart';
import 'domain/market_marker.dart';
import 'domain/market_playback.dart';
import 'domain/movement.dart';
import 'domain/news_feed.dart';
import 'domain/portfolio_view.dart';
import 'domain/ticker.dart';
import 'market_controller.dart';

/// `clockBehind`: the server clock is before the last applied tick, which
/// happens after a device clock that was ahead has been corrected.
enum AccountStatus { loading, ready, clockBehind, storageError }

/// Why trading is closed.
enum TradeBlock {
  /// Market data or the ledger is not there yet, or the app was resumed and the
  /// clock has not been checked again.
  loading,

  /// No server time has ever been seen; the device clock alone is not trusted.
  clockUnsynced,

  /// The ledger cannot be read or written. Nothing was deleted.
  storage,

  /// The file of the ledger is damaged. It stays that way until
  /// [AccountController.startOver] or a restart of the app, even if the file
  /// opens again: only some of its pages may be damaged.
  ledgerDamaged,

  /// The market was started anew and the ledger belongs to the one before.
  /// Nothing of the new one is applied to it. It stays that way until
  /// [AccountController.startInNewMarket].
  marketReset,

  /// The ledger is from a newer version of the app, which has to be updated.
  appOutdated,

  clockBehind,

  /// No published tick covers the time: the downloaded data has run out.
  dataEnded,

  /// A stock with an active stop-loss has no prices for a stretch of time in
  /// which the order may have fired. Trading opens when they arrive.
  pricesMissing,
}

/// How [AccountController.startOver] ended.
enum StartOver {
  /// The old ledger was put aside.
  startedOver,

  /// Nothing is wrong with the ledger; it is in use again.
  kept,

  /// Nothing was changed.
  failed,
}

/// Owns the player's ledger: opens it, applies what the market did and places
/// orders (docs/veri-modeli.md sections 6 and 7).
///
/// Nothing touches the ledger before [MarketController.settled] and a server
/// time has been seen, nor between a pause and the end of the refresh that
/// follows the resume, because the device clock may have been changed in
/// between. Everything that uses it runs in one queue, one action at a time,
/// and reads the time and the market data when it starts.
///
/// No method throws. After a failure trading is closed and [account] keeps its
/// last value. A failure to write the file is retried at every tick; any other
/// one, which would only repeat, when the app is resumed, when new market data
/// arrives and by [retry]. A damaged ledger is not opened again.
class AccountController extends ChangeNotifier with WidgetsBindingObserver {
  AccountController({
    required MarketController market,
    required Future<LedgerDatabase> Function() openLedger,
    Future<void> Function(ArchiveReason reason)? archiveLedger,
    ProgressCarry? carry,
    this.openTimeout = const Duration(seconds: 30),
  })  : _market = market, // ignore: prefer_initializing_formals
        _openLedger = openLedger, // ignore: prefer_initializing_formals
        _archiveLedger = archiveLedger, // ignore: prefer_initializing_formals
        _carry = carry { // ignore: prefer_initializing_formals
    // Not in [start], which waits for the first frame: a pause before that
    // counts too.
    WidgetsBinding.instance.addObserver(this);
  }

  /// Without events the cursor is written when it is this far behind.
  static const int _cursorLagMs = 60000;

  /// The server time has whole seconds, so a refresh can move the clock back by
  /// less than one. A cursor that is ahead by less does not show; the ledger
  /// still refuses an order until the clock has reached it.
  static const int _clockStepMs = 1000;

  final MarketController _market;
  final Future<LedgerDatabase> Function() _openLedger;

  /// Moves the file of the closed ledger away. Null only in tests that never
  /// start over.
  final Future<void> Function(ArchiveReason reason)? _archiveLedger;

  /// Null only in tests that never start in a new market.
  final ProgressCarry? _carry;

  /// How often a failure to read [_carry] is still tried again.
  int _carryReadsLeft = 3;

  /// An open that takes longer is given up as a storage failure, so that it
  /// cannot hold the queue for ever.
  final Duration openTimeout;

  LedgerDatabase? _ledger;
  AccountState? _account;
  List<AppliedEvent> _events = const [];
  List<Movement> _movements = const [];

  bool _hasDividend = false;
  ProgressState? _progress;

  /// The market data that the ledger was last found to belong to, or not to be
  /// known to belong to another market. Nothing else is applied to it.
  MarketSnapshot? _matched;

  /// The market data and the market day of the cursor at the last evaluation of
  /// the level. Not a memory of the days it saw: older data may lack some.
  (MarketSnapshot, int)? _evaluatedAt;
  bool _evaluationQueued = false;

  /// Whether the ledger may have movements that [_movements] does not.
  bool _movementsStale = true;
  _Failure? _failure;
  bool _pricesMissing = false;

  bool _started = false;
  bool _disposed = false;
  Ticker? _ticker;
  MarketSnapshot? _seenSnapshot;
  String? _lastReport;
  bool _auditReported = false;
  (AccountStatus, TradeBlock?, bool, AwaySummary?) _published =
      (AccountStatus.loading, TradeBlock.loading, true, null);

  /// Completes, never with an error, when everything queued so far is done.
  Future<void> _tail = Future.value();

  /// The sync that is queued but has not started, and what it is to do.
  Future<void>? _queuedSync;
  bool _reopen = false;

  /// The time of a pause whose cursor is still to be written, the last account
  /// of which the player was told everything, and whether there was nothing left
  /// to tell about the absence before it. Read then and not when the sync
  /// starts, which may be after the resume.
  ({int atMs, AccountState? seen, bool awayTold})? _flush;

  bool _paused = false;

  /// From a pause until the refresh after the resume has ended.
  bool _clockUnchecked = false;
  int _pauses = 0;

  /// The pause after which a resume waits for its refresh.
  int? _awaitedPause;

  _Absence _absence = _Absence.unknown;
  AwaySummary? _awaySummary;

  /// The value of [_pauses] at the last catch-up with a time that the server
  /// has confirmed since the start or that pause. Only when it is the present
  /// one does the ledger have all of the absence.
  int? _caughtUpIn;

  /// The device's moment of the start or the last resume; see [_returnMs].
  int? _returnMark;

  /// The account at the return, and its total then: after the first catch-up
  /// that followed it, or the last one that still had something from before it.
  /// Null until then. What is applied later is told by [notices].
  ({AccountState account, int? totalKurus})? _atReturn;

  /// The ledger does not have all of the absence, because the published data
  /// has ended or prices are missing. Only new market data changes that.
  bool _absenceIncomplete = false;

  /// The events for [notices], each with the account before it.
  List<({AppliedEvent event, AccountState before})> _notices = [];

  /// The events that a notice has told, whether or not that could be stored;
  /// see [ProgressStore.toldKey].
  final _noticed = <String>{};

  /// An open that was given up but has not ended.
  bool _lateOpen = false;

  /// The account after the last applied event or order; null until the first
  /// market data has been applied, and while it belongs to another market.
  AccountState? get account => _account;

  /// Every market event applied since the app started, oldest first, those
  /// applied by an order included. [startOver] and [startInNewMarket] empty it,
  /// because the orders of a new ledger have the same ids again. What the player
  /// is still to be told is in [notices] and [awaySummary].
  List<AppliedEvent> get appliedEvents => _events;

  /// What happened since the player is here and is still to be told by a notice,
  /// oldest first. What happened before the return is told by [awaySummary].
  List<AppliedEvent> get notices => [for (final n in _notices) n.event];

  /// The player has seen the notice for [event], one of the [notices] or of a
  /// short [awaySummary]. A later summary leaves it out, also after a restart
  /// if that could be stored. Those that are left do not count as told when the
  /// player leaves: the next summary has them.
  void markNoticeShown(AppliedEvent event) => markNoticesShown([event]);

  /// The same for one notice that told all [events].
  void markNoticesShown(Iterable<AppliedEvent> events) {
    final notices = Set<AppliedEvent>.identity()..addAll(this.notices);
    final told = [
      for (final event in events)
        if (notices.contains(event) ||
            (_awaySummary?.events.contains(event) ?? false))
          event,
    ];
    if (told.isEmpty) return;
    _noticed.addAll(told.map(ProgressStore.toldKey));
    unawaited(_write((store) => store.markTold(told)));
    if (!told.any(notices.contains)) return;
    _notices.removeWhere((n) => told.any((e) => identical(e, n.event)));
    notifyListeners();
  }

  /// The last 20 trades and dividends, newest first. The same list as long as
  /// there is no new one.
  List<Movement> get movements => _movements;

  /// Whether the player has ever bought or sold something. The [movements] are
  /// never empty again after that: only those who hold shares get a dividend.
  bool get hasTraded => _movements.isNotEmpty;

  /// Whether one of the [movements] is a purchase of shares.
  bool get hasBoughtStock =>
      _movements.any((m) => m.kind == MovementKind.stockBuy);

  /// Another number after the ledger was replaced by a new one.
  int get ledgerNumber => _ledgerNumber;
  int _ledgerNumber = 0;

  /// Level, lessons and marks; null until the ledger has been read. The check
  /// of the next level follows a moment after the first one.
  ProgressState? get progress => _progress;

  /// Whether a dividend has ever been paid, also one that is no longer among
  /// the [movements].
  bool get hasDividend => _hasDividend;

  /// What happened while the player was away; null if there is nothing to tell.
  /// It is read from the ledger, so it comes again at every start until
  /// [markAwayShown]. Another absence before that replaces it with one that
  /// covers both.
  AwaySummary? get awaySummary => _awaySummary;

  /// Whether an [awaySummary] may still come from the refresh and the
  /// evaluation that follow the start or a resume. False when the refresh did
  /// not reach the server, or did not bring the prices up to the return: the
  /// summary then waits for one that does.
  bool get awayPending {
    if (_absence != _Absence.unknown || _failure != null) return false;
    final refreshed = _started &&
        !_clockUnchecked &&
        (_market.settled || _market.status == MarketStatus.empty);
    return !refreshed || _checkedVisit != null && !_absenceIncomplete;
  }

  AccountStatus get status {
    if (_failure != null) return AccountStatus.storageError;
    final account = _account;
    if (account == null || _clockUnchecked) return AccountStatus.loading;
    return account.cursorMs - _market.nowMs() >= _clockStepMs
        ? AccountStatus.clockBehind
        : AccountStatus.ready;
  }

  /// Whether trading is closed because of [TradeBlock.marketReset].
  bool get marketReset => _failure?.block == TradeBlock.marketReset;

  bool canTrade(int nowMs) => tradeBlock(nowMs) == null;

  /// Why nothing can be traded at [nowMs], null if it can. Cheap enough for
  /// every build.
  ///
  /// Events that have come due since the last tick do not close trading: the
  /// next order applies them first.
  TradeBlock? tradeBlock(int nowMs) {
    final failure = _failure;
    if (failure != null) return failure.block;
    if (_market.settled && !_market.clockSynced) return TradeBlock.clockUnsynced;
    final account = _account;
    final playback = _market.playback;
    if (account == null || playback == null || _clockUnchecked) {
      return TradeBlock.loading;
    }
    if (account.cursorMs - nowMs >= _clockStepMs) return TradeBlock.clockBehind;
    final tickMs = playback.coveringTickMs(max(nowMs, account.cursorMs));
    if (tickMs == null) return TradeBlock.dataEnded;
    if (tickMs < account.cursorMs) return TradeBlock.clockBehind;
    return _pricesMissing ? TradeBlock.pricesMissing : null;
  }

  /// Starts following the market. Call it after the first frame: the ledger is
  /// opened as soon as there is market data.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _returnMark ??= _market.clockMark();
    _seenSnapshot = _market.snapshot;
    _market.addListener(_marketChanged);
    if (!_paused) _startTicker();
    unawaited(_requestSync());
  }

  /// Tries again after a failure, with a new connection to the ledger.
  Future<void> retry() => _requestSync(reopen: true);

  /// Puts a damaged ledger aside and opens a new one, with the starting cash
  /// and at level 1. Fails unless [tradeBlock] is [TradeBlock.ledgerDamaged].
  ///
  /// The error may have been a single false one, so the ledger is opened and
  /// checked first; if nothing is wrong with it, it is kept. If the device
  /// cannot read or write the file at the moment, that says nothing about the
  /// ledger: this fails and nothing is moved.
  ///
  /// After [StartOver.failed] the old ledger is still in its place and this can
  /// be called again. If the new one cannot be opened, [tradeBlock] says why
  /// and it is tried again as after any failure.
  Future<StartOver> startOver() => _enqueue(() async {
        final archive = _archiveLedger;
        if (_disposed ||
            archive == null ||
            !_isDamaged) {
          return StartOver.failed;
        }
        final visit = _checkedVisit;
        try {
          // SQLite removes the log by its name when a connection closes, so
          // one that did not close could take that of the new ledger.
          await _ledger?.close();
          _ledger = null;
          if (await _reopenIfSound(visit)) {
            _publish(changed: true);
            _requestEvaluation();
            return StartOver.kept;
          }
          await _ledger?.close();
          _ledger = null;
          await archive(ArchiveReason.damaged);
        } on Object catch (e, st) {
          if (e is! _OpenTimeout && !isLedgerStorageFailure(e)) _report(e, st);
          return StartOver.failed;
        }
        _forgetLedger();
        final snapshot = _market.snapshot;
        if (_dataReady && snapshot != null) {
          await _catchUpHere(snapshot, _market.nowMs());
          await _caughtUp(visit);
        }
        _publish(changed: true);
        _requestEvaluation();
        return StartOver.startedOver;
      });

  /// Opens the ledger and uses it again if it is sound. If not, it may be left
  /// open. Throws what does not say anything about the ledger: [_OpenTimeout],
  /// when the file is still in use, and a storage failure.
  Future<bool> _reopenIfSound(int? visit) async {
    try {
      final ledger = _ledger = await _open();
      unawaited(_reportAudit(ledger));
      if (!await isLedgerSound(ledger)) return false;
      _progress = (await ProgressStore(ledger).loadStored())
          .withNext(_progress?.next);
      _evaluatedAt = null;
      _movementsStale = true;
      await _load(LedgerStore(ledger));
    } on Object catch (e) {
      if (e is _OpenTimeout || isLedgerStorageFailure(e)) rethrow;
      return false; // the damage itself has been reported
    }
    _failure = null;
    final snapshot = _market.snapshot;
    if (_dataReady && snapshot != null) {
      await _catchUpHere(snapshot, _market.nowMs());
      await _caughtUp(visit);
      if (_isDamaged) return false;
    }
    return true;
  }

  /// Puts the ledger of the market before aside and opens one for the present
  /// market, with the starting cash. Titles, lessons and pop-ups stay, money,
  /// holdings and orders do not. Does nothing unless [marketReset].
  ///
  /// The result is whether the old ledger was moved; if not, it is still in its
  /// place and this can be called again. The app may die at any point: either
  /// the old ledger is whole and in its place, or the next start opens the new
  /// one with what [ProgressCarry] kept.
  Future<bool> startInNewMarket() => _enqueue(() async {
        final archive = _archiveLedger;
        final carry = _carry;
        if (_disposed || !marketReset || archive == null || carry == null) {
          return false;
        }
        final snapshot = _market.snapshot;
        if (snapshot == null) return false;
        final visit = _checkedVisit;
        try {
          final ledger = _ledger ??= await _open();
          final progress = ProgressStore(ledger);
          // The sync that follows new market data may still be waiting.
          if (await progress.checkMarket(snapshot) != MarketMatch.other) {
            return false;
          }
          await carry.write(await progress.loadCarried());
          await ledger.emptyLog();
          await ledger.close();
          _ledger = null;
          await archive(ArchiveReason.market);
        } on Object catch (e, st) {
          if (isLedgerDamaged(e)) {
            _fail(e, st);
          } else if (e is! _OpenTimeout && !isLedgerStorageFailure(e)) {
            _report(e, st);
          }
          // Lessons can still be stored in it.
          if (_ledger == null && !_isDamaged && _dataReady) {
            await _catchUpHere(snapshot, _market.nowMs());
          }
          _publish(changed: false);
          return false;
        }
        _forgetLedger();
        if (_dataReady) {
          await _catchUpHere(snapshot, _market.nowMs());
          await _caughtUp(visit);
        }
        _publish(changed: true);
        _requestEvaluation();
        return true;
      });

  /// The orders and cancellations of [LedgerStore], at the time and with the
  /// market data of the moment they start. Any failure to use the ledger is
  /// [TradeError.storage] or [TradeError.ledgerDamaged]; before there is an
  /// account the result is [TradeError.eventsPending]. Listeners are notified
  /// before the result arrives.
  Future<OrderResult> tradeStock({
    required String clientOrderId,
    required String companyId,
    required TradeSide side,
    required int qty,
  }) =>
      _order((store, snapshot, nowMs) => store.tradeStock(
          clientOrderId: clientOrderId,
          companyId: companyId,
          side: side,
          qty: qty,
          snapshot: snapshot,
          nowMs: nowMs));

  Future<OrderResult> placeStop({
    required String clientOrderId,
    required String companyId,
    required int qty,
    required int triggerKurus,
  }) =>
      _order((store, snapshot, nowMs) => store.placeStop(
          clientOrderId: clientOrderId,
          companyId: companyId,
          qty: qty,
          triggerKurus: triggerKurus,
          snapshot: snapshot,
          nowMs: nowMs));

  Future<OrderResult> buyFund({
    required String clientOrderId,
    required String fundId,
    required int amountKurus,
  }) =>
      _order((store, snapshot, nowMs) => store.placeFundOrder(
          clientOrderId: clientOrderId,
          fundId: fundId,
          side: TradeSide.buy,
          amountKurus: amountKurus,
          snapshot: snapshot,
          nowMs: nowMs));

  /// [units] are micro-units.
  Future<OrderResult> sellFund({
    required String clientOrderId,
    required String fundId,
    required int units,
  }) =>
      _order((store, snapshot, nowMs) => store.placeFundOrder(
          clientOrderId: clientOrderId,
          fundId: fundId,
          side: TradeSide.sell,
          units: units,
          snapshot: snapshot,
          nowMs: nowMs));

  Future<OrderResult> cancelStop(int id) => _order((store, snapshot, nowMs) =>
      store.cancelStop(id: id, snapshot: snapshot, nowMs: nowMs));

  Future<OrderResult> cancelFundOrder(int id) =>
      _order((store, snapshot, nowMs) =>
          store.cancelFundOrder(id: id, snapshot: snapshot, nowMs: nowMs));

  /// The writes of [ProgressStore]. They work whenever the ledger is open, also
  /// while trading is closed. The result is whether it is stored; listeners are
  /// notified before it arrives. A failure does not close trading, unless it
  /// shows that the ledger is damaged; nothing can be stored then.
  ///
  /// The last missing lesson raises the level before the result arrives.
  Future<bool> completeLesson(String id) =>
      _write((store) => store.completeLesson(id), evaluate: true);

  Future<bool> markPopupSeen(String id) =>
      _write((store) => store.markPopupSeen(id));

  Future<bool> markNewsSeen(int seenMs, {String? companyId}) =>
      _write((store) => store.markNewsSeen(seenMs, companyId: companyId));

  Future<bool> markLevelShown(int level) =>
      _write((store) => store.markLevelShown(level));

  Future<bool> markTourDone() => _write((store) => store.markTourDone());

  Future<bool> markGuestWarned() => _write((store) => store.markGuestWarned());

  /// The player has seen [awaySummary] as it is at this call. If that could not
  /// be stored the result is false and the summary stays.
  Future<bool> markAwayShown() async {
    final shown = _awaySummary;
    if (shown == null) return false;
    return _write((store) async {
      await store.markAway(shown.untilMs, shown.afterKurus);
      final current = _awaySummary;
      _awaySummary = null;
      if (current == null || identical(current, shown)) return;
      // A later one, which repeats what was seen, was made in between.
      _absence = _Absence.unknown;
      await _tellAbsence();
    });
  }

  /// Done when everything queued so far, and what that queued, is done.
  @visibleForTesting
  Future<void> get idle async {
    Future<void> tail;
    do {
      tail = _tail;
      await tail;
    } while (!identical(tail, _tail));
  }

  /// What happens at every tick.
  @visibleForTesting
  void tick() => unawaited(_requestSync());

  // --------------------------------------------------------------- triggers

  void _marketChanged() {
    final snapshot = _market.snapshot;
    final isNew = !identical(snapshot, _seenSnapshot);
    _seenSnapshot = snapshot;
    unawaited(_requestSync(reopen: isNew));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _stopTicker();
      _pauses++;
      // One that still waits has the earlier time of leaving, which counts.
      if (!_clockUnchecked && _dataReady && _flush == null) {
        _flush = (
          atMs: _market.nowMs(),
          seen: _notices.firstOrNull?.before ?? _account,
          awayTold: _absence == _Absence.told && _awaySummary == null,
        );
      }
      _notices = [];
      _clockUnchecked = true;
      _absence = _Absence.unknown;
      _absenceIncomplete = false;
      _atReturn = null;
      unawaited(_requestSync());
    } else if (state == AppLifecycleState.resumed) {
      _paused = false;
      if (_started) _startTicker();
      if (_clockUnchecked) {
        _returnMark = _market.clockMark();
        unawaited(_checkClock());
      } else {
        // It was only inactive or hidden.
        unawaited(_requestSync(reopen: true));
      }
    }
  }

  /// Opens the gate of [_clockUnchecked] when the refresh after the resume has
  /// ended, unless the app was paused again before that.
  Future<void> _checkClock() async {
    final pause = _pauses;
    if (_awaitedPause == pause) return;
    _awaitedPause = pause;
    await _market.refreshAfterResume();
    if (_disposed || pause != _pauses) return;
    _clockUnchecked = false;
    await _requestSync(reopen: true);
  }

  void _startTicker() {
    _ticker ??= Ticker(nowMs: _market.nowMs)
      ..addListener(tick)
      ..start();
  }

  void _stopTicker() {
    _ticker?.dispose();
    _ticker = null;
  }

  // ------------------------------------------------------------------ queue

  /// Runs [action] when everything queued before it is done, failed or not.
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then((_) {}, onError: _report);
    return result;
  }

  /// Queues a sync, or adds to one that has not started. [reopen] matters only
  /// after a failure.
  Future<void> _requestSync({bool reopen = false}) {
    _reopen |= reopen;
    return _queuedSync ??= _enqueue(_sync);
  }

  bool get _dataReady =>
      _started &&
      !_disposed &&
      !_clockUnchecked &&
      _market.settled &&
      _market.clockSynced;

  /// [_pauses] if [MarketController.nowMs] can be used and the server has
  /// confirmed it, else null.
  int? get _checkedVisit =>
      _dataReady && _market.clockChecked ? _pauses : null;

  Future<void> _sync() async {
    final flush = _flush;
    final reopen = _reopen;
    _queuedSync = null;
    _flush = null;
    _reopen = false;
    final snapshot = _market.snapshot;
    // A pause comes first even if the player is back already: what happened
    // after it belongs to the absence.
    final nowMs = flush?.atMs ?? (_dataReady ? _market.nowMs() : null);
    final visit = flush == null ? _checkedVisit : null;
    if (flush != null && _dataReady) unawaited(_requestSync());
    if (_disposed || nowMs == null || snapshot == null) {
      _publish(changed: false);
      return;
    }

    final failure = _failure;
    if (failure != null) {
      if (!failure.retryable && !reopen || _isDamaged) return;
      if (reopen) await _closeLedger();
    } else if (!_isDue(snapshot, nowMs,
        flushCursor: flush != null ||
            _atReturn == null ||
            visit != null && _absence == _Absence.unknown)) {
      if (flush != null) {
        await _markLeaving(flush.seen, snapshot, told: flush.awayTold);
      } else {
        _noteReturn(snapshot);
      }
      await _caughtUp(visit);
      _publish(changed: false);
      _requestEvaluation();
      return;
    }
    final before = _account;
    final eventsBefore = _events.length;
    if (flush == null) {
      await _catchUpHere(snapshot, nowMs);
    } else {
      await _catchUp(snapshot, nowMs);
      await _markLeaving(flush.seen, snapshot, told: flush.awayTold);
    }
    await _caughtUp(visit);
    _publish(changed: _changedSince(before, eventsBefore));
    _requestEvaluation();
  }

  Future<OrderResult> _order(
      Future<OrderResult> Function(
              LedgerStore store, MarketSnapshot snapshot, int nowMs)
          place) {
    return _enqueue(() async {
      final snapshot = _market.snapshot;
      if (_disposed) return const OrderRejected(TradeError.storage);
      if (!_dataReady || snapshot == null) {
        return const OrderRejected(TradeError.eventsPending);
      }
      if (_failure case final failure? when !failure.retryable) {
        return _refused;
      }
      final nowMs = _market.nowMs();
      final visit = _checkedVisit;
      final before = _account;
      final eventsBefore = _events.length;
      final result = await _catchUpAndPlace(place, snapshot, nowMs);
      await _caughtUp(visit);
      _publish(changed: _changedSince(before, eventsBefore));
      _requestEvaluation();
      return result;
    });
  }

  /// The catch-up comes first and on its own, because the result of an order
  /// does not tell which events it applied: its own catch-up, at the same time
  /// and with the same data, then finds none.
  Future<OrderResult> _catchUpAndPlace(
      Future<OrderResult> Function(LedgerStore, MarketSnapshot, int) place,
      MarketSnapshot snapshot,
      int nowMs) async {
    await _catchUpHere(snapshot, nowMs);
    final ledger = _ledger;
    if (_failure != null || ledger == null) return _refused;
    if (_account == null) return const OrderRejected(TradeError.eventsPending);

    final store = LedgerStore(ledger);
    final OrderResult result;
    _movementsStale = true;
    try {
      result = await place(store, snapshot, nowMs);
    } on Object catch (e, st) {
      _fail(e, st);
      return _refused;
    }
    if (result is OrderRejected) {
      if (result.error == TradeError.storage) {
        _failure = const _Failure(TradeBlock.storage, retryable: true);
      } else {
        _movementsStale = false;
      }
      return result;
    }
    try {
      await _load(store);
    } on Object catch (e, st) {
      // The order is in the ledger, whatever this says.
      _fail(e, st);
    }
    return result;
  }

  bool get _isDamaged => _failure?.block == TradeBlock.ledgerDamaged;

  /// The answer to an order that the ledger could not take.
  OrderRejected get _refused => OrderRejected(switch (_failure?.block) {
        TradeBlock.ledgerDamaged => TradeError.ledgerDamaged,
        TradeBlock.marketReset => TradeError.marketReset,
        _ => TradeError.storage,
      });

  // --------------------------------------------------------------- progress

  Future<bool> _write(Future<void> Function(ProgressStore store) write,
      {bool evaluate = false}) {
    return _enqueue(() async {
      final ledger = _ledger;
      final before = _progress;
      if (_disposed || _isDamaged || ledger == null || before == null) {
        return false;
      }
      final store = ProgressStore(ledger);
      try {
        await write(store);
      } on Object catch (e, st) {
        _failProgress(e, st);
        _publish(changed: false);
        return false;
      }
      try {
        _progress = (await store.loadStored()).withNext(before.next);
      } on Object catch (e, st) {
        // It is in the ledger, whatever this says; the evaluation at the next
        // tick reads it again.
        _evaluatedAt = null;
        _failProgress(e, st);
      }
      if (evaluate) {
        _evaluatedAt = null;
        await _evaluate();
      }
      _publish(changed: _progressChangedSince(before));
      return !_isDamaged;
    });
  }

  /// Only damage closes trading. A failure to write the file is not reported.
  void _failProgress(Object error, StackTrace stack) {
    if (isLedgerDamaged(error)) {
      _fail(error, stack);
    } else if (!isLedgerStorageFailure(error)) {
      _report(error, stack);
    }
  }

  /// Queues an evaluation of the level if a market day has closed or there is
  /// new market data since the last one. It is an action of its own, so that
  /// orders that are already waiting go first.
  void _requestEvaluation() {
    if (_evaluationQueued || _evaluationKey == null) return;
    _evaluationQueued = true;
    unawaited(_enqueue(() async {
      _evaluationQueued = false;
      final before = _progress;
      await _evaluate();
      await _tellAbsence();
      _publish(changed: _progressChangedSince(before));
    }));
  }

  /// What an evaluation now would look at; null if that is what the last one
  /// did, or if there is nothing to look at.
  (MarketSnapshot, int)? get _evaluationKey {
    final snapshot = _market.snapshot;
    final account = _account;
    if (_disposed ||
        _ledger == null ||
        _failure != null ||
        snapshot == null ||
        // It may have come after the last catch-up.
        !identical(snapshot, _matched) ||
        account == null) {
      return null;
    }
    final day = MarketPlayback.marketDayStart(account.cursorMs);
    final last = _evaluatedAt;
    return last != null && identical(last.$1, snapshot) && last.$2 == day
        ? null
        : (snapshot, day);
  }

  /// A failure leaves [progress] as it is, and trading open unless the ledger
  /// is damaged. One to write the file is tried again at the next tick, any
  /// other one at the next reason for an evaluation.
  Future<void> _evaluate() async {
    final key = _evaluationKey;
    if (key == null) return;
    try {
      _progress = await ProgressStore(_ledger!).evaluate(key.$1);
      _evaluatedAt = key;
    } on Object catch (e, st) {
      if (isLedgerStorageFailure(e)) return;
      _evaluatedAt = key;
      _failProgress(e, st);
    }
  }

  // ---------------------------------------------------------------- absence

  /// When the player came back, by the clock as it is known now: a refresh may
  /// have corrected it since.
  int _returnMs(int nowMs) => switch (_returnMark) {
        final mark? => min(_market.timeOfMark(mark), nowMs),
        null => nowMs,
      };

  /// A catch-up while the player is here. What happened up to the return
  /// belongs to the absence, what comes after it to the [notices]. So as long
  /// as the ledger lacks something from before the return, it goes there first.
  /// That can also be when a refresh that still runs has corrected the clock.
  ///
  /// If the app is paused meanwhile, the events belong to the next absence.
  Future<void> _catchUpHere(MarketSnapshot snapshot, int nowMs) async {
    final pauses = _pauses;
    if (_absence == _Absence.unknown) {
      final returnMs = _returnMs(nowMs);
      final tickMs = catchUpTarget(snapshot, returnMs);
      final cursorMs = _account?.cursorMs;
      if (returnMs < nowMs &&
          tickMs != null &&
          (cursorMs == null || cursorMs < tickMs)) {
        await _catchUp(snapshot, returnMs);
        if (_failure != null || pauses != _pauses) return;
        _atReturn = null;
        _noteReturn(snapshot);
      }
    }
    final before = _account;
    final eventsBefore = _events.length;
    await _catchUp(snapshot, nowMs);
    if (pauses != _pauses) return;
    if (_atReturn != null && before != null) {
      _notices.addAll([
        for (final event in _events.skip(eventsBefore))
          if (event is! DividendApplied || event.amountKurus > 0)
            (event: event, before: before),
      ]);
    }
    if (_failure == null) _noteReturn(snapshot);
  }

  void _noteReturn(MarketSnapshot snapshot) {
    final account = _account;
    if (_atReturn != null || account == null) return;
    _atReturn = (account: account, totalKurus: _totalKurus(account, snapshot));
  }

  /// Whether the ledger has everything up to the return.
  bool _hasAbsence(AccountState account, MarketSnapshot snapshot) {
    final returnMs = _returnMs(_market.nowMs());
    final endMs = MarketPlayback(snapshot).dataEndMs;
    return endMs != null &&
        returnMs < endMs &&
        account.cursorMs >= (catchUpTarget(snapshot, returnMs) ?? 0);
  }

  /// After a catch-up at a time read in [visit]; see [_caughtUpIn].
  Future<void> _caughtUp(int? visit) async {
    if (visit == null || _failure != null) return;
    _caughtUpIn = visit;
    await _tellAbsence();
  }

  /// Makes [awaySummary] once the catch-up and the evaluation after the start
  /// or a resume are done; before that, and afterwards, it does nothing.
  ///
  /// A pause that comes in the middle leaves the absence untold, and with it
  /// the stored time of leaving.
  Future<void> _tellAbsence() async {
    if (_absence != _Absence.unknown ||
        _failure != null ||
        _caughtUpIn != _pauses) {
      return;
    }
    final ledger = _ledger;
    final account = _account;
    final snapshot = _market.snapshot;
    if (ledger == null || account == null || snapshot == null) {
      // A new ledger that waits for the first published tick.
      _absence = _Absence.told;
      return;
    }
    // The sync that follows new market data comes back here.
    final atReturn = _atReturn;
    if (!identical(snapshot, _matched) || atReturn == null) return;
    _absenceIncomplete = _progress?.awaySinceMs != null &&
        !_hasAbsence(account, snapshot);
    if (_absenceIncomplete) return;
    try {
      final stored = await ProgressStore(ledger).loadStored();
      AwaySummary? summary;
      if (stored.awaySinceMs case final sinceMs?) {
        if (_evaluationKey != null) return;
        final untilMs = atReturn.account.cursorMs;
        final leftMs = stored.awayLeftMs;
        final told = {...stored.awayTold, ..._noticed};
        final store = LedgerStore(ledger);
        summary = buildAwaySummary(
          sinceMs: sinceMs,
          untilMs: untilMs,
          leftMs: leftMs,
          traded: await store.hasOwnTrade(
              afterMs: leftMs ?? sinceMs, untilMs: untilMs),
          beforeKurus: stored.awayTotalKurus,
          afterKurus: atReturn.totalKurus,
          events: [
            for (final event in await store.loadEvents(
                afterMs: sinceMs, untilMs: untilMs))
              if (!told.contains(ProgressStore.toldKey(event))) event,
          ],
          // The cursor can be ahead of a clock that has been corrected.
          feed: newsFeed(snapshot, min(untilMs, _market.nowMs())),
          companyIds: {
            for (final p in atReturn.account.positions)
              if (p.kind == InstrumentKind.stock) p.instrumentId,
          },
          newLevel: stored.level > stored.levelShown ? stored.level : null,
        );
      }
      if (_caughtUpIn != _pauses) return;
      _awaySummary =
          summary?.presentation == AwayPresentation.none ? null : summary;
      _absence = _Absence.told;
    } on Object catch (e, st) {
      if (isLedgerStorageFailure(e)) return; // the next tick tries again
      // If the ledger turns out to be sound, the absence is still to be told.
      if (!isLedgerDamaged(e)) _absence = _Absence.failed;
      _failProgress(e, st);
    }
  }

  /// Stores that the player left now and knows everything up to now, or up to
  /// the cursor of [seen] if events were applied after it. If the absence before
  /// was not [told], that time stays: the next summary covers both, and what was
  /// between them. A failure does the same; damage also closes trading.
  Future<void> _markLeaving(AccountState? seen, MarketSnapshot snapshot,
      {required bool told}) async {
    final ledger = _ledger;
    final unseen = seen != null &&
        _events.isNotEmpty &&
        _events.last.timeMs > seen.cursorMs;
    final now = _account;
    final account = unseen ? seen : now;
    if (_failure != null || ledger == null) return;
    if (now == null || account == null) return;
    final store = ProgressStore(ledger);
    try {
      if (!told && (await store.loadStored()).awaySinceMs != null) {
        await store.markLeftUntold();
      } else {
        await store.markAway(account.cursorMs, _totalKurus(account, snapshot),
            leftMs: now.cursorMs);
      }
      _progress = (await store.loadStored()).withNext(_progress?.next);
    } on Object catch (e, st) {
      _failProgress(e, st);
    }
  }

  /// The total value at the cursor of [account]; null if a price is unknown.
  static int? _totalKurus(AccountState account, MarketSnapshot snapshot) {
    final (:pricesKurus, :navsE4) =
        heldQuotes(account, MarketPlayback(snapshot), account.cursorMs);
    return PortfolioView.build(account, pricesKurus, navsE4).totalKurus;
  }

  // ----------------------------------------------------------------- ledger

  /// Whether a catch-up at [nowMs] has something to write: an event, or a
  /// cursor that lags, or whether [snapshot] has not been matched yet. Looks at
  /// the loaded account only, not at the ledger.
  bool _isDue(MarketSnapshot snapshot, int nowMs, {required bool flushCursor}) {
    final account = _account;
    if (account == null || !identical(snapshot, _matched)) return true;
    try {
      final targetMs = catchUpTarget(snapshot, nowMs);
      if (targetMs == null || targetMs <= account.cursorMs) return false;
      final event = nextEvent(snapshot, account,
          after: EventKey.afterCursor(account.cursorMs), untilMs: targetMs);
      if (event != null) return true;
      final coveredMs = coveredUntilMs(snapshot, account, untilMs: targetMs);
      _pricesMissing = coveredMs < targetMs;
      return coveredMs - account.cursorMs >= (flushCursor ? 1 : _cursorLagMs);
    } on Object {
      // The catch-up meets the same error and handles it.
      return true;
    }
  }

  /// Opens the ledger if it is not open, gives a new one its starting state,
  /// applies the events up to [nowMs] and loads the account. Sets or clears
  /// [_failure].
  ///
  /// A new ledger stays empty, and [account] null, while no tick has been
  /// published at [nowMs]. One of another market is left as it is.
  Future<void> _catchUp(MarketSnapshot snapshot, int nowMs) async {
    try {
      var ledger = _ledger;
      final isOpened = ledger == null;
      if (ledger == null) {
        ledger = _ledger = await _open();
        unawaited(_reportAudit(ledger));
      }
      final isNew = !await ledger.isInitialized();
      if (isNew) {
        final tickMs = catchUpTarget(snapshot, nowMs);
        if (tickMs == null) {
          _failure = null;
          return;
        }
        await ProgressStore(ledger).start(
            marketMs: tickMs,
            marketMarker: marketMarker(snapshot),
            carried: await _readCarried());
      }
      // The ledger has it, or it is of a change that was not completed.
      if (isNew || isOpened) await _carry?.clear();
      if (!identical(snapshot, _matched)) {
        final progress = ProgressStore(ledger);
        if (await progress.checkMarket(snapshot) == MarketMatch.other) {
          _progress ??= await progress.loadStored();
          _leaveMarket();
          return;
        }
        _matched = snapshot;
      }
      final store = LedgerStore(ledger);
      final result = await store.catchUp(snapshot, nowMs);
      if (result.events.isNotEmpty) {
        _events = List.unmodifiable([..._events, ...result.events]);
        _movementsStale = true;
      }
      _pricesMissing = result.pending;
      await _load(store);
      _failure = null;
      _lastReport = null;
    } on Object catch (e, st) {
      _fail(e, st);
    }
  }

  Future<CarriedProgress?> _readCarried() async {
    try {
      return await _carry?.read();
    } on FormatException catch (e, st) {
      // The player must be able to go on; the old ledger still has it.
      _report(e, st);
      return null;
    } on FileSystemException catch (e, st) {
      // It may be readable at the next tick, but not for ever.
      if (_carryReadsLeft-- > 0) rethrow;
      _report(e, st);
      return null;
    }
  }

  /// The ledger is of another market: its holdings have no price in this one
  /// and what happened in it is no longer worth telling.
  void _leaveMarket() {
    _failure = const _Failure(TradeBlock.marketReset, retryable: false);
    _account = null;
    _movements = const [];
    _movementsStale = true;
    _hasDividend = false;
    _pricesMissing = false;
    _awaySummary = null;
    _absence = _Absence.unknown;
    _forgetNotices();
  }

  void _forgetNotices() {
    _notices = [];
    _noticed.clear();
    _atReturn = null;
    _absenceIncomplete = false;
  }

  Future<void> _load(LedgerStore store) async {
    final account = await store.load();
    if (_movementsStale) {
      _movements = List.unmodifiable(await store.loadMovements());
      // Once true it stays true.
      _hasDividend = _hasDividend || await store.hasDividend();
      _movementsStale = false;
    }
    // From here on only [_write] and [_evaluate] change it.
    _progress ??= await ProgressStore(_ledger!).loadStored();
    _account = account;
  }

  /// There is never a second connection: one that was given up may still be
  /// migrating the file. Until it has ended and is closed, opening fails.
  Future<LedgerDatabase> _open() async {
    if (_lateOpen) throw const _OpenTimeout();
    final opening = _openLedger();
    return opening.timeout(openTimeout, onTimeout: () {
      _lateOpen = true;
      unawaited(_closeLate(opening));
      throw const _OpenTimeout();
    });
  }

  Future<void> _closeLate(Future<LedgerDatabase> opening) async {
    try {
      await (await opening).close();
    } on Object catch (e, st) {
      if (!isLedgerStorageFailure(e)) _report(e, st);
    } finally {
      _lateOpen = false;
    }
  }

  void _fail(Object error, StackTrace stack) {
    final cause = ledgerErrorCause(error);
    final retryable = cause is _OpenTimeout || isLedgerStorageFailure(cause);
    _failure = _Failure(
        cause is LedgerTooNew
            ? TradeBlock.appOutdated
            : isLedgerDamaged(cause)
                ? TradeBlock.ledgerDamaged
                : TradeBlock.storage,
        retryable: retryable);
    // Those two are states of the device, not errors of the app.
    if (!retryable && cause is! LedgerTooNew) _report(cause, stack);
  }

  /// Once for a row of failures with the same message. This and [_reportAudit]
  /// are the only ways for an error of the ledger to the device log.
  void _report(Object error, StackTrace stack) {
    final shown = ledgerErrorForLog(error);
    final text = '$shown';
    if (text == _lastReport) return;
    _lastReport = text;
    _log(shown, stack);
  }

  /// What the audit after a migration says is wrong, once per start of the app
  /// however often the ledger is opened. It does not close trading, and it does
  /// not take part in [_lastReport], which is about failures in a row.
  Future<void> _reportAudit(LedgerDatabase ledger) async {
    final problem = await ledger.openAudit;
    if (problem == null || _auditReported || _disposed) return;
    _auditReported = true;
    _log(ledgerErrorForLog(problem), null);
  }

  void _log(Object shown, StackTrace? stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: shown,
      stack: stack,
      library: 'account controller',
    ));
  }

  Future<void> _closeLedger() async {
    final ledger = _ledger;
    _ledger = null;
    try {
      await ledger?.close();
    } on Object catch (e, st) {
      _report(e, st);
    }
  }

  /// Drops everything that was read from a ledger that is no longer there.
  void _forgetLedger() {
    _ledgerNumber++;
    _account = null;
    _events = const [];
    _movements = const [];
    _movementsStale = true;
    _hasDividend = false;
    _progress = null;
    _evaluatedAt = null;
    _matched = null;
    _awaySummary = null;
    _forgetNotices();
    _pricesMissing = false;
    _failure = null;
  }

  // ---------------------------------------------------------- notifications

  /// Whether listeners see another account than [before]. The cursor is not
  /// part of that. An open order never changes, so its id is enough.
  bool _changedSince(AccountState? before, int eventsBefore) {
    if (_events.length != eventsBefore) return true;
    final after = _account;
    if (identical(before, after)) return false;
    if (before == null || after == null) return true;
    return before.cashKurus != after.cashKurus ||
        !listEquals(before.positions, after.positions) ||
        !listEquals([for (final s in before.activeStops) s.id],
            [for (final s in after.activeStops) s.id]) ||
        !listEquals([for (final f in before.pendingFundOrders) f.id],
            [for (final f in after.pendingFundOrders) f.id]);
  }

  bool _progressChangedSince(ProgressState? before) {
    final after = _progress;
    if (identical(before, after)) return false;
    if (before == null || after == null) return true;
    List<(int?, int)>? check(ProgressState p) => p.next == null
        ? null
        : [for (final c in p.next!.conditions) (c.metMs, c.heldDays)];
    return before.level != after.level ||
        before.newsSeenMs != after.newsSeenMs ||
        before.levelShown != after.levelShown ||
        before.tourDone != after.tourDone ||
        before.guestWarned != after.guestWarned ||
        !mapEquals(before.lessonsDone, after.lessonsDone) ||
        !setEquals(before.popupsSeen, after.popupsSeen) ||
        !mapEquals(before.companyNewsSeenMs, after.companyNewsSeenMs) ||
        !listEquals(check(before), check(after));
  }

  /// Notifies once if the account or the progress [changed], or [status],
  /// [tradeBlock], [awayPending] or [awaySummary] did since the last time.
  void _publish({required bool changed}) {
    if (_disposed) return;
    final state =
        (status, tradeBlock(_market.nowMs()), awayPending, _awaySummary);
    if (!changed && state == _published) return;
    _published = state;
    notifyListeners();
  }

  /// The running action finishes, those behind it do nothing, then the ledger
  /// is closed.
  @override
  void dispose() {
    if (_started) _market.removeListener(_marketChanged);
    WidgetsBinding.instance.removeObserver(this);
    _stopTicker();
    _disposed = true;
    unawaited(_enqueue(_closeLedger));
    super.dispose();
  }
}

/// What is known about the time before the last start or resume.
enum _Absence {
  /// Not yet looked at.
  unknown,

  /// [AccountController.awaySummary] says it, or there is nothing to say.
  told,

  /// An error of the app; the next resume tries again.
  failed,
}

class _OpenTimeout implements Exception {
  const _OpenTimeout();
}

class _Failure {
  const _Failure(this.block, {required this.retryable});
  final TradeBlock block;

  /// Whether the same call may work at the next tick.
  final bool retryable;
}

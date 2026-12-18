import 'dart:async';

import 'package:flutter/foundation.dart';

/// Notifies listeners once per step boundary of the server clock (every 10 s
/// by default). Each boundary is one fresh one-shot timer, so delays never
/// accumulate drift.
class Ticker extends ChangeNotifier {
  Ticker({required this._nowMs, this._stepMs = 10000});

  final int Function() _nowMs;
  final int _stepMs;
  Timer? _timer;
  int _target = 0;
  bool _disposed = false;

  void start() {
    if (_disposed || _timer != null) return;
    _schedule(_nowMs());
  }

  void _schedule(int fromMs) {
    _target = (fromMs ~/ _stepMs + 1) * _stepMs;
    final delay = _target - _nowMs();
    _timer = Timer(Duration(milliseconds: delay < 1 ? 1 : delay), _fire);
  }

  void _fire() {
    _timer = null;
    if (_disposed) return;
    final now = _nowMs();
    // A timer may fire a little before the boundary; never count one
    // boundary twice. A larger backward jump (clock offset corrected) means
    // the old target is stale: re-anchor on the current time instead.
    final reached = now >= _target - _stepMs
        ? (now > _target ? now : _target)
        : now;
    notifyListeners();
    if (_disposed) return;
    _schedule(reached);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

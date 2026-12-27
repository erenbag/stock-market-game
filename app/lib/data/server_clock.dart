import 'dart:io' show HttpDate;

/// Estimates the server's clock from the HTTP `Date` header.
///
/// "Now" everywhere in the app is [nowMs]. This is the only place that may
/// read the device clock.
class ServerClock {
  ServerClock({int Function()? deviceNowMs})
      : _deviceNowMs = deviceNowMs ?? _systemNowMs;

  /// Restores a clock saved with [toJson]; malformed input yields an
  /// unsynced clock with zero offset.
  factory ServerClock.fromJson(
    Map<String, Object?> json, {
    int Function()? deviceNowMs,
  }) {
    final clock = ServerClock(deviceNowMs: deviceNowMs);
    final offset = json['offset_ms'];
    final synced = json['synced'];
    if (offset is int && synced is bool) {
      clock.offsetMs = offset;
      clock.synced = synced;
    }
    return clock;
  }

  static int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;

  /// `Date` has one-second resolution; the true time lies in [T, T+1 s), so
  /// the midpoint halves the worst-case error.
  static const int _midpointMs = 500;

  final int Function() _deviceNowMs;

  /// Server time minus device time, in milliseconds.
  int offsetMs = 0;

  /// True once a valid `Date` header was seen (now or in a restored state).
  bool synced = false;

  /// Updates the offset from a response `Date` header received at
  /// [receivedAtDeviceMs] (device clock). Missing or bad headers are ignored.
  void updateFromDateHeader(String? httpDate, int receivedAtDeviceMs) {
    if (httpDate == null || httpDate.isEmpty) return;
    final DateTime parsed;
    try {
      parsed = HttpDate.parse(httpDate);
    } on Exception {
      return;
    }
    offsetMs =
        parsed.millisecondsSinceEpoch + _midpointMs - receivedAtDeviceMs;
    synced = true;
  }

  /// Estimated server time, UTC epoch ms.
  int nowMs() => _deviceNowMs() + offsetMs;

  /// A moment that [timeOf] can turn into server time later, when the offset
  /// may have been corrected.
  int mark() => _deviceNowMs();

  /// The server time of a [mark], by the offset of now.
  int timeOf(int mark) => mark + offsetMs;

  Map<String, Object?> toJson() => {'offset_ms': offsetMs, 'synced': synced};
}

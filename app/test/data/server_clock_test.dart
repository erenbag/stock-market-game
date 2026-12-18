import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/server_clock.dart';

// Server time T = 2027-01-01T06:30:00Z (a whole second, as in the Date header).
final int t = DateTime.utc(2027, 1, 1, 6, 30).millisecondsSinceEpoch;
const String dateHeader = 'Fri, 01 Jan 2027 06:30:00 GMT';

void main() {
  late int device;
  late ServerClock clock;

  setUp(() {
    device = 0;
    clock = ServerClock(deviceNowMs: () => device);
  });

  test('starts unsynced with zero offset and follows the device clock', () {
    device = 123456;
    expect(clock.synced, isFalse);
    expect(clock.offsetMs, 0);
    expect(clock.nowMs(), 123456);
  });

  test('device clock 2 h ahead: nowMs matches server time within 1000 ms', () {
    // The response arrives at true server time T + 500 ms.
    final serverTrue = t + 500;
    device = serverTrue + 7200000;
    clock.updateFromDateHeader(dateHeader, device);
    expect(clock.synced, isTrue);
    expect(clock.offsetMs, -7200000);
    // 3 s later on the device, server time is also 3 s later.
    device += 3000;
    expect((clock.nowMs() - (serverTrue + 3000)).abs(), lessThanOrEqualTo(1000));
  });

  test('device clock 3 h behind is corrected too', () {
    final serverTrue = t + 500;
    device = serverTrue - 10800000;
    clock.updateFromDateHeader(dateHeader, device);
    expect(clock.offsetMs, 10800000);
    expect((clock.nowMs() - serverTrue).abs(), lessThanOrEqualTo(1000));
  });

  test('midpoint correction: offset is T + 500 - receivedAt', () {
    clock.updateFromDateHeader(dateHeader, 1000);
    expect(clock.offsetMs, t + 500 - 1000);
  });

  test('1.0 s and 1.9 s response delay stay within 1000 ms of true time', () {
    // Delay is the round trip; the server stamps Date=T at the start of the
    // second, so the response arrives at true time T + delay/2 (T+500, T+950).
    for (final c in [(1000, t + 500), (1900, t + 950)]) {
      final (delayMs, trueAtReceipt) = c;
      final d = ServerClock(deviceNowMs: () => trueAtReceipt + 5000000);
      d.updateFromDateHeader(dateHeader, trueAtReceipt + 5000000);
      expect(delayMs, greaterThan(0));
      expect((d.nowMs() - trueAtReceipt).abs(), lessThanOrEqualTo(1000),
          reason: 'delay $delayMs ms');
    }
    // Pin the exact midpoint so the constant cannot drift.
    final a = ServerClock(deviceNowMs: () => 0)
      ..updateFromDateHeader(dateHeader, 0);
    expect(a.nowMs(), t + 500);
  });

  test('missing, empty or unparseable Date leaves a fresh clock unsynced', () {
    for (final h in [null, '', 'garbage', 'Fri, 99 Foo 2027 99:99:99 GMT']) {
      clock.updateFromDateHeader(h, 5000);
      expect(clock.synced, isFalse, reason: '$h');
      expect(clock.offsetMs, 0, reason: '$h');
    }
  });

  test('bad Date after a good one keeps offset and synced', () {
    device = t + 500 + 7200000;
    clock.updateFromDateHeader(dateHeader, device);
    final offset = clock.offsetMs;
    clock.updateFromDateHeader('garbage', device);
    clock.updateFromDateHeader(null, device);
    expect(clock.offsetMs, offset);
    expect(clock.synced, isTrue);
  });

  test('toJson/fromJson restores offset and synced, then updates', () {
    device = t + 500 + 7200000;
    clock.updateFromDateHeader(dateHeader, device);
    final json = clock.toJson();
    expect(json, {'offset_ms': -7200000, 'synced': true});

    final restored = ServerClock.fromJson(json, deviceNowMs: () => device);
    expect(restored.offsetMs, -7200000);
    expect(restored.synced, isTrue);
    expect(restored.nowMs(), t + 500);

    // New header with a different device clock replaces the offset.
    restored.updateFromDateHeader(dateHeader, t + 500 + 60000);
    expect(restored.offsetMs, -60000);
  });

  test('unsynced clock round-trips as unsynced', () {
    final restored =
        ServerClock.fromJson(clock.toJson(), deviceNowMs: () => 0);
    expect(restored.synced, isFalse);
    expect(restored.offsetMs, 0);
  });

  test('malformed JSON falls back to offset 0, unsynced, no throw', () {
    for (final j in <Map<String, Object?>>[
      {},
      {'offset_ms': 'x', 'synced': true},
      {'offset_ms': 5, 'synced': 'yes'},
      {'offset_ms': 1.5, 'synced': true},
    ]) {
      final c = ServerClock.fromJson(j, deviceNowMs: () => 0);
      expect(c.offsetMs, 0, reason: '$j');
      expect(c.synced, isFalse, reason: '$j');
    }
  });
}

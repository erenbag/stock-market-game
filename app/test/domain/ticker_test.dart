import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/ticker.dart';

void main() {
  // Starts 3 s after a 10 s boundary.
  const base = 1798761600000 + 3000;

  test('notifies once per 10 s boundary and never in between', () {
    fakeAsync((async) {
      int now() => base + async.elapsed.inMilliseconds;
      final ticker = Ticker(nowMs: now);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();

      async.elapse(const Duration(milliseconds: 6999));
      expect(n, 0);
      async.elapse(const Duration(milliseconds: 1));
      expect(n, 1);
      async.elapse(const Duration(milliseconds: 9999));
      expect(n, 1);
      async.elapse(const Duration(milliseconds: 1));
      expect(n, 2);
      async.elapse(const Duration(seconds: 30));
      expect(n, 5);

      ticker.dispose();
      async.elapse(const Duration(seconds: 30));
      expect(n, 5);
    });
  });

  test('start is idempotent', () {
    fakeAsync((async) {
      int now() => base + async.elapsed.inMilliseconds;
      final ticker = Ticker(nowMs: now);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();
      ticker.start();
      async.elapse(const Duration(seconds: 7));
      expect(n, 1);
      ticker.dispose();
    });
  });

  test('a timer firing early does not notify twice for one boundary', () {
    fakeAsync((async) {
      var skew = 0;
      int now() => base + async.elapsed.inMilliseconds + skew;
      final ticker = Ticker(nowMs: now);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();
      // The device clock steps back 4 ms, so the first timer fires early
      // (clock reads 9996, boundary is 10000).
      skew = -4;
      async.elapse(const Duration(milliseconds: 7000));
      expect(n, 1);
      // The next boundary is 20000; the clock reads 9996 + elapsed.
      async.elapse(const Duration(milliseconds: 10003));
      expect(n, 1);
      async.elapse(const Duration(milliseconds: 2));
      expect(n, 2);
      ticker.dispose();
    });
  });

  test('keeps ticking every 10 s after the clock moves back 2 h', () {
    fakeAsync((async) {
      var skew = 0;
      int now() => base + async.elapsed.inMilliseconds + skew;
      final ticker = Ticker(nowMs: now);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();
      skew = -const Duration(hours: 2).inMilliseconds;
      // The pending timer fires, sees the jump and must re-anchor.
      async.elapse(const Duration(milliseconds: 7000));
      expect(n, 1);
      async.elapse(const Duration(seconds: 30));
      expect(n, 4);
      ticker.dispose();
    });
  });

  test('re-anchors when the clock offset is corrected after first sync', () {
    fakeAsync((async) {
      // Device clock 2 h fast; the first download corrects the offset.
      var offset = 0;
      int now() =>
          base +
          const Duration(hours: 2).inMilliseconds +
          async.elapsed.inMilliseconds +
          offset;
      final ticker = Ticker(nowMs: now);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();
      async.elapse(const Duration(seconds: 12));
      expect(n, 1);
      offset = -const Duration(hours: 2).inMilliseconds;
      async.elapse(const Duration(seconds: 10));
      final afterFix = n;
      async.elapse(const Duration(seconds: 40));
      expect(n - afterFix, 4);
      ticker.dispose();
    });
  });

  test('custom step', () {
    fakeAsync((async) {
      int now() => 1000000 + async.elapsed.inMilliseconds;
      final ticker = Ticker(nowMs: now, stepMs: 5000);
      var n = 0;
      ticker.addListener(() => n++);
      ticker.start();
      async.elapse(const Duration(seconds: 15));
      expect(n, 3);
      ticker.dispose();
    });
  });
}

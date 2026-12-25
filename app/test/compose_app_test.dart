import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/app_version.dart';
import 'package:stockgame/data/server_clock.dart';
import 'package:stockgame/main.dart';

import 'support/fixture_site.dart';

void main() {
  test('both controllers share one market and the ledger opens on start',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('compose_app_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final site = FixtureSite.load();
    final requests = <http.Request>[];
    final app = composeApp(
      supportDir: dir,
      client: MockClient((request) async {
        requests.add(request);
        final body =
            site[request.url.path.substring('/stock-market-game/'.length)];
        return body == null
            ? http.Response('', 404)
            : http.Response.bytes(body, 200);
      }),
      version: const AppVersion(name: '9.8.7', build: '1'),
      publicKey: FixtureSite.publicKey,
      clock: ServerClock(deviceNowMs: () => FixtureSite.nowMs)..synced = true,
    );
    addTearDown(app.market.dispose);
    final ledger = File(p.join(dir.path, 'ledger.sqlite'));

    await app.market.start();
    await pumpEventQueue();
    expect(app.market.settled, isTrue);
    expect(ledger.existsSync(), isFalse);

    app.account.start();
    await app.account.idle;
    expect(app.account.status, AccountStatus.ready);
    expect(app.account.account!.cashKurus, 10000000);
    expect(ledger.existsSync(), isTrue);
    expect(requests.where((r) => r.url.path.endsWith('manifest.json')),
        hasLength(1));
    expect(requests.first.headers['User-Agent'], 'stockgame/9.8.7');

    app.account.dispose();
    await app.account.idle;
  });

  test('a damaged ledger is put aside in the directory of the app', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('compose_app_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ledger = File(p.join(dir.path, 'ledger.sqlite'))
      ..writeAsBytesSync(List.filled(8192, 65));
    final site = FixtureSite.load();
    final app = composeApp(
      supportDir: dir,
      client: MockClient((request) async => http.Response.bytes(
          site[request.url.path.substring('/stock-market-game/'.length)]!,
          200)),
      version: const AppVersion(name: '9.8.7', build: '1'),
      publicKey: FixtureSite.publicKey,
      clock: ServerClock(deviceNowMs: () => FixtureSite.nowMs)..synced = true,
    );
    addTearDown(app.market.dispose);
    final onError = FlutterError.onError;
    addTearDown(() => FlutterError.onError = onError);
    final reported = <Object>[];
    FlutterError.onError = (details) => reported.add(details.exception);
    await app.market.start();
    app.account.start();
    expect(await app.account.startOver(), StartOver.startedOver);
    expect(reported, hasLength(1));
    expect(app.account.account!.cashKurus, 10000000);
    expect(
        File(p.join(dir.path, 'ledger-damaged-1', 'ledger.sqlite'))
            .readAsBytesSync(),
        List.filled(8192, 65));
    expect(ledger.existsSync(), isTrue);

    app.account.dispose();
    await app.account.idle;
  });
}

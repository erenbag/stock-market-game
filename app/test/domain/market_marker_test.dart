import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/market_marker.dart';

import '../support/hand_snapshot.dart';
import '../support/reset_market.dart';

void main() {
  test('the first daily candle of the three smallest ids', () {
    expect(marketMarker(resetMarket()), resetMarker);
    expect(marketMarker(resetMarket(more: ['C4', 'D1'], days: 3)), resetMarker);
  });

  test('none without three companies that have a daily candle', () {
    expect(marketMarker(handSnapshot()), isNull);
    expect(marketMarker(resetMarket(without: ['C2'])), isNull);
    final whole = resetMarket();
    for (final candles in [null, const <Candle>[]]) {
      expect(
          marketMarker(handSnapshot(universe: whole.universe, c1d: {
            ...whole.candles1d.byCompany,
            'C2': ?candles,
          }..removeWhere((id, _) => candles == null && id == 'C2'))),
          isNull);
    }
  });

  test('the same candles are the same market', () {
    expect(matchMarket(resetMarker, resetMarket()), MarketMatch.same);
  });

  test('new days and new companies do not matter, first ids included', () {
    expect(matchMarket(resetMarker, resetMarket(days: 400)), MarketMatch.same);
    expect(matchMarket(resetMarker, resetMarket(more: ['A1', 'C4'])),
        MarketMatch.same);
  });

  test('one kuruş of one close makes it another market', () {
    expect(matchMarket(resetMarker, resetMarket(c1Close: 4051)),
        MarketMatch.other);
  });

  test('a missing company leaves it open', () {
    expect(matchMarket(resetMarker, resetMarket(without: ['C2'])),
        MarketMatch.unknown);
  });

  test('unless one that is there differs', () {
    expect(
        matchMarket(resetMarker, resetMarket(without: ['C2'], c1Close: 4051)),
        MarketMatch.other);
  });

  test('a marker that cannot be read says nothing', () {
    for (final marker in ['', 'x', '|']) {
      expect(matchMarket(marker, resetMarket()), MarketMatch.unknown,
          reason: '"$marker"');
    }
  });
}

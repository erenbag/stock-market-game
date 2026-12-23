/// What changed the player's cash or holdings, for the list of last movements.
library;

import 'account.dart';

enum MovementKind { stockBuy, stockSale, stopSale, fundBuy, fundSale, dividend }

class Movement {
  const Movement({
    required this.kind,
    required this.timeMs,
    required this.instrumentId,
    required this.qty,
    required this.price,
    required this.cashKurus,
  });

  final MovementKind kind;

  /// Market time.
  final int timeMs;
  final String instrumentId;

  /// Shares, or micro-units of a fund. For a dividend the shares it was paid on.
  final int qty;

  /// Per share in kurus, per fund unit in TL x 10^4; the dividend per share.
  final int price;

  /// What came in, or, negative, what went out; commission included.
  final int cashKurus;

  InstrumentKind get instrumentKind => switch (kind) {
        MovementKind.fundBuy || MovementKind.fundSale => InstrumentKind.fund,
        _ => InstrumentKind.stock,
      };
}

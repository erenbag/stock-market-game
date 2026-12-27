import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'trading_app.dart';

/// The sentences of the first tour, in its order.
const tourOffice = 'Monitöre dokun: borsa orada.';
const tourMarket = 'İstediğin hisseyi seç. Bu bir öneri değildir.';
const tourStock = "Bu hisseden almak için AL'a dokun.";
const tourBuy = "Adet 1 hazır, istersen değiştir. Onaylamak için AL'a dokun.";
const tourDone = "İlk hisseni aldın. Değeri Portföy'de.";

const guestTitle = 'İlerlemen bu telefonda';
const guestBody = 'İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya '
    'da telefon değiştirirsen kaybolur.';

final tourMonitor = find.bySemanticsLabel('Monitör');
final tourRow = find.byKey(const ValueKey('row-C1'));
final tourConfirm = find.byKey(const ValueKey('trade-confirm'));

/// Whether [sentence] is the one that can be seen, with its [button].
void expectStep(String? sentence, {String button = 'Turu geç'}) {
  for (final text in [tourOffice, tourMarket, tourStock, tourBuy, tourDone]) {
    expect(find.text(text).hitTestable(),
        text == sentence ? findsOneWidget : findsNothing,
        reason: text);
  }
  expect(find.text(button).hitTestable(),
      sentence == null ? findsNothing : findsOneWidget);
}

extension TourPlayer on TradingApp {
  Future<void> touch(Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// From the office to the sheet, as the tour says.
  Future<void> tourToSheet() async {
    await touch(tourMonitor);
    await touch(tourRow);
    await touch(find.text('AL'));
  }

  Future<void> tourToEnd() async {
    await tourToSheet();
    await touch(tourConfirm);
  }
}

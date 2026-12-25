import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/valuation.dart';

import '../support/hand_snapshot.dart';

const _now = 1000000000000;
const _week = 604800000;

const _company = Company(
    id: 'BLKS',
    name: 'Bulutkuşu Yazılım',
    sectorId: 'tech',
    sharesOutstanding: 1000000);

/// A report [weeksAgo] weeks before [_now].
EarningsRecord _report(int weeksAgo,
        {int net = 6000000, int book = 2400, String company = 'BLKS'}) =>
    EarningsRecord(
        companyId: company,
        timeMs: _now - weeksAgo * _week,
        netIncomeKurus: net,
        bookValuePerShareKurus: book);

List<EarningsRecord> _four({int net = 6000000, int book = 2400}) =>
    [for (var i = 1; i <= 4; i++) _report(i, net: net, book: book)];

Valuation _value(List<EarningsRecord> earnings,
        {int price = 4000, Company company = _company}) =>
    valuationAt(handSnapshot(earnings: earnings), company, price, _now);

void main() {
  test('price to earnings and price to book, times 100', () {
    // 4000 * 1000000 / (24000000 * 13) = 12.82; 4000 / 2400 = 1.667
    final v = _value(_four());
    expect(v.peX100, 1282);
    expect(v.pbX100, 167);
  });

  test('exactly a half rounds up', () {
    // 13 * 1 / (8 * 13) = 0.125
    expect(
        _value(_four(net: 2),
                price: 13,
                company: const Company(
                    id: 'BLKS', name: 'B', sectorId: 'tech', sharesOutstanding: 1))
            .peX100,
        13);
    // 201 / 200 = 1.005
    expect(_value(_four(book: 200), price: 201).pbX100, 101);
  });

  test('three reports give no price to earnings, the book value still counts',
      () {
    final v = _value([_report(1), _report(2), _report(3)]);
    expect(v.peX100, isNull);
    expect(v.pbX100, 167);
  });

  test('no report gives neither', () {
    final v = _value([]);
    expect(v.peX100, isNull);
    expect(v.pbX100, isNull);
  });

  test('a year without profit gives no price to earnings', () {
    expect(_value(_four(net: 0)).peX100, isNull);
    expect(_value(_four(net: -1)).peX100, isNull);
    expect(
        _value([
          _report(1, net: -18000000),
          _report(2),
          _report(3),
          _report(4),
        ]).peX100,
        isNull);
  });

  test('a losing week counts in the sum', () {
    // -6 + 10 + 10 + 10 million = 24 million
    final v = _value([
      _report(1, net: -6000000),
      _report(2, net: 10000000),
      _report(3, net: 10000000),
      _report(4, net: 10000000),
    ]);
    expect(v.peX100, 1282);
  });

  test('the last 4 by time and the latest book value, whatever the order', () {
    final v = _value([
      _report(3),
      _report(5, net: 900000000, book: 100),
      _report(1),
      _report(4, book: 1000),
      _report(2, book: 1000),
    ]);
    expect(v.peX100, 1282);
    expect(v.pbX100, 167);
  });

  test('a report at now counts', () {
    final v = _value([_report(0), _report(1), _report(2), _report(3)]);
    expect(v.peX100, 1282);
  });

  test('a report after now never counts', () {
    final next = EarningsRecord(
        companyId: 'BLKS',
        timeMs: _now + 1,
        netIncomeKurus: 900000000,
        bookValuePerShareKurus: 100);
    final v = _value([next, ..._four()]);
    expect(v.peX100, 1282);
    expect(v.pbX100, 167);

    final three = _value([next, _report(1), _report(2), _report(3)]);
    expect(three.peX100, isNull);
  });

  test('reports of other companies do not count', () {
    final v = _value([
      _report(0, net: 900000000, book: 100, company: 'GNSK'),
      _report(1),
      _report(2),
      _report(3),
    ]);
    expect(v.peX100, isNull);
    expect(v.pbX100, 167);
  });

  test('a book value of 0 gives no price to book', () {
    final v = _value([
      _report(1, book: 0),
      _report(2),
      _report(3),
      _report(4),
    ]);
    expect(v.pbX100, isNull);
    expect(v.peX100, 1282);
  });

  test('products beyond int64 stay exact', () {
    // 4e12 * 1e9 / (2.4e18 * 13) = 128.2051...
    final v = _value(_four(net: 600000000000000000),
        price: 4000000000000,
        company: const Company(
            id: 'BLKS',
            name: 'B',
            sectorId: 'tech',
            sharesOutstanding: 1000000000));
    expect(v.peX100, 12821);
  });

  test('a net income sum beyond int64 does not wrap', () {
    // 2.6e12 * 1e8 / (2e19 * 13) = 1
    final v = _value(_four(net: 5000000000000000000),
        price: 2600000000000,
        company: const Company(
            id: 'BLKS',
            name: 'B',
            sectorId: 'tech',
            sharesOutstanding: 100000000));
    expect(v.peX100, 100);
  });

  test('a ratio that does not fit int64 is null', () {
    final v = _value(_four(net: 1, book: 1), price: 9000000000000000000);
    expect(v.peX100, isNull);
    expect(v.pbX100, isNull);
  });

  test('the largest ratios that fit are kept', () {
    expect(_value(_four(book: 1), price: 90000000000000000).pbX100,
        9000000000000000000);
  });

  group('the value table', () {
    ValueRow row(String name, {int? price, int? pe, int? pb}) => (
          company: Company(
              id: name, name: name, sectorId: 'tech', sharesOutstanding: 1),
          priceKurus: price,
          ratios: Valuation(peX100: pe, pbX100: pb),
        );
    final rows = [
      row('Derinsu', price: 9730, pe: 847, pb: 112),
      row('Çaybahçe', price: 3020, pe: null, pb: 132),
      row('Zeytin', price: null, pe: 1282, pb: null),
      row('Akımhane', price: 1145, pe: 847, pb: 94),
    ];
    List<String> names(ValueColumn column, {bool descending = false}) => [
          for (final r in sortValueRows(rows, column, descending: descending))
            r.company.name,
        ];

    test('by name', () {
      expect(names(ValueColumn.name),
          ['Akımhane', 'Çaybahçe', 'Derinsu', 'Zeytin']);
      expect(names(ValueColumn.name, descending: true),
          ['Zeytin', 'Derinsu', 'Çaybahçe', 'Akımhane']);
    });

    test('a missing value is last in both directions, equals go by name', () {
      expect(names(ValueColumn.pe),
          ['Akımhane', 'Derinsu', 'Zeytin', 'Çaybahçe']);
      expect(names(ValueColumn.pe, descending: true),
          ['Zeytin', 'Akımhane', 'Derinsu', 'Çaybahçe']);
      expect(names(ValueColumn.price),
          ['Akımhane', 'Çaybahçe', 'Derinsu', 'Zeytin']);
      expect(names(ValueColumn.pb, descending: true),
          ['Çaybahçe', 'Derinsu', 'Akımhane', 'Zeytin']);
    });

    test('the given list is not changed', () {
      sortValueRows(rows, ValueColumn.price);
      expect(rows.first.company.name, 'Derinsu');
    });
  });
}

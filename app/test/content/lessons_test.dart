import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/config/game_config.g.dart';
import 'package:stockgame/data/lesson_loader.dart';
import 'package:stockgame/domain/lesson.dart';

/// Lessons that are not written yet. Whoever adds a file deletes its line; the
/// list and this comment go away with the last lesson.
const _notWrittenYet = {
  'al-sat',
  'emir-turleri',
  'parayi-bolmek',
  'fon-ve-risk',
  'mum-grafikleri',
  'trend',
  'destek-direnc',
  'haber',
  'tuzak-soylenti',
  'tuzak-ucuzladi',
  'tuzak-zarari-buyutmek',
  'temettu',
  'fk',
  'pd-dd',
  'ortalama-rsi',
  'cesitlendirme',
};

/// Advice and promises, in lower case.
const _forbidden = [
  'almalısın',
  'satmalısın',
  'kesin kazan',
  'garanti',
  'öneriyoruz',
  'tavsiye ederiz',
];

/// Lower case with single spaces and without the difference between ı and i, so
/// that text typed without Turkish letters ("GARANTI") is found too.
String _fold(String text) => text
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll(RegExp(r'\s+'), ' ');

List<String> _forbiddenIn(String text) {
  final folded = _fold(text);
  return [
    for (final pattern in _forbidden)
      if (folded.contains(_fold(pattern))) pattern,
  ];
}

/// Every string of a decoded JSON file, whatever field it is in.
Iterable<String> _strings(Object? json) sync* {
  if (json is String) yield json;
  if (json is List) yield* json.expand(_strings);
  if (json is Map) yield* json.values.expand(_strings);
}

/// Ids of the lessons whose text depends on a commission of 1 per mille, if
/// the game charges another rate. Lessons that only name the commission count
/// too: they may show an amount without the rate.
List<String> _outdatedByCommission(Map<String, String> textById, int ppm) => [
      if (ppm != 1000)
        for (final MapEntry(:key, :value) in textById.entries)
          if (_fold(value).contains(RegExp('binde (1|bir)(?![0-9])|komisyon')))
            key,
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final files = {
    for (final file in Directory('assets/lessons/tr').listSync())
      file.uri.pathSegments.last: file as File,
  };
  final infoById = {for (final info in lessonCatalog) info.id: info};

  group('the catalogue', () {
    test('has the 17 planned lessons in order', () {
      expect(
        [
          for (final l in lessonCatalog)
            (l.id, l.level, l.trigger?.name, l.needsRealLife),
        ],
        [
          ('al-sat', 1, 'stockScreen', true),
          ('emir-turleri', 1, 'fundOrderPlaced', true),
          ('komisyon', 1, 'firstTrade', true),
          ('parayi-bolmek', 1, 'concentrationWarning', false),
          ('fon-ve-risk', 1, 'fundList', true),
          ('mum-grafikleri', 2, 'candleChart', false),
          ('trend', 2, null, true),
          ('destek-direnc', 2, null, true),
          ('haber', 2, 'newsTab', true),
          ('tuzak-soylenti', 2, 'rumorSeen', true),
          ('tuzak-ucuzladi', 2, 'boughtLoser', true),
          ('tuzak-zarari-buyutmek', 2, null, true),
          ('temettu', 2, 'dividendPaid', true),
          ('fk', 3, 'valuationTable', true),
          ('pd-dd', 3, null, true),
          ('ortalama-rsi', 3, 'indicators', true),
          ('cesitlendirme', 3, null, true),
        ],
      );
    });

    test('has 17 different ids; 5, 8 and 4 lessons per level', () {
      expect({for (final l in lessonCatalog) l.id}, hasLength(17));
      int count(int level) =>
          lessonCatalog.where((l) => l.level == level).length;
      expect([count(1), count(2), count(3)], [5, 8, 4]);
    });

    test('uses every trigger for exactly one lesson', () {
      final used = [
        for (final l in lessonCatalog)
          ?l.trigger,
      ];
      expect(used, hasLength(12));
      expect(used.toSet(), LessonTrigger.values.toSet());
    });
  });

  group('the Turkish files', () {
    test('every lesson has a file, except those not written yet', () {
      expect(
        {
          for (final l in lessonCatalog)
            if (!files.containsKey('${l.id}.json')) l.id,
        },
        _notWrittenYet,
        reason: 'when a file is added, delete its id from _notWrittenYet',
      );
    });

    test('there is no file without a lesson in the catalogue', () {
      expect(
        files.keys.toSet().difference(
            {for (final l in lessonCatalog) '${l.id}.json'}),
        isEmpty,
      );
    });

    files.forEach((name, file) {
      group(name, () {
        test('is plain UTF-8 without a BOM or split letters', () {
          final bytes = file.readAsBytesSync();
          expect(bytes.take(3), isNot([0xEF, 0xBB, 0xBF]), reason: 'has a BOM');
          // "s" + a combining cedilla looks like "ş" but escapes the text scan.
          expect(utf8.decode(bytes), isNot(contains(RegExp('[\u0300-\u036f]'))));
        });

        test('loads from the app bundle', () async {
          final id = name.replaceAll('.json', '');
          final info = infoById[id];
          expect(info, isNotNull, reason: '$id is not in the catalogue');
          final lesson = await LessonLoader(rootBundle).load(info!, 'tr');
          expect(lesson.id, id);
        });

        test('gives no advice and promises nothing', () {
          for (final text in _strings(jsonDecode(file.readAsStringSync()))) {
            expect(_forbiddenIn(text), isEmpty, reason: 'in "$text"');
          }
        });
      });
    });

    test('match the commission of the game', () {
      final textById = {
        for (final MapEntry(:key, :value) in files.entries)
          key.replaceAll('.json', ''):
              _strings(jsonDecode(value.readAsStringSync())).join(' '),
      };
      expect(
        _outdatedByCommission(textById, GameConfig.commissionPpm),
        isEmpty,
        reason: 'the commission is ${GameConfig.commissionPpm} ppm, but these '
            'lessons were written for 1 per mille: update them',
      );
    });
  });

  group('the checks themselves', () {
    test('find advice in any case and spacing', () {
      expect(_forbiddenIn('Bu hisseyi ALMALISIN.'), ['almalısın']);
      expect(_forbiddenIn('Hemen satmalısın!'), ['satmalısın']);
      expect(_forbiddenIn('Kesin\nkazanç, GARANTİ.'), ['kesin kazan', 'garanti']);
      // Typed on a keyboard without Turkish letters.
      expect(_forbiddenIn('GARANTI, KESIN KAZAN!'), ['kesin kazan', 'garanti']);
      expect(_forbiddenIn('Bu hisseyi almalisin.'), ['almalısın']);
      expect(_forbiddenIn('Bunu öneriyoruz, tavsiye ederiz.'),
          ['öneriyoruz', 'tavsiye ederiz']);
      expect(_forbiddenIn('Fiyat düşebilir de çıkabilir de.'), isEmpty);
    });

    test('look into nested fields', () {
      expect(
        _strings({
          'a': 'x',
          'b': ['y', 3],
          'c': {'d': ['z']},
        }),
        ['x', 'y', 'z'],
      );
    });

    test('name the lessons to update when the commission changes', () {
      const texts = {
        'a': "Oran Binde 1'dir.",
        'b': 'Binde bir ödersin.',
        'c': 'Üstüne 0,42 TL KOMİSYON ödersin.',
        'd': 'Oran binde 15 olur.',
        'e': 'Mumun gövdesi.',
      };
      expect(_outdatedByCommission(texts, 2000), ['a', 'b', 'c']);
      expect(_outdatedByCommission(texts, 1000), isEmpty);
    });
  });
}

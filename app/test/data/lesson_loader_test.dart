import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/lesson_loader.dart';
import 'package:stockgame/domain/lesson.dart';

const _withNote = LessonInfo('ornek', level: 1);
const _withoutNote = LessonInfo('ornek', level: 1, needsRealLife: false);

/// A valid lesson; every test gets its own copy to break.
Map<String, dynamic> _valid() => {
      'id': 'ornek',
      'title': 'Başlık',
      'popup': 'Tek cümle.',
      'body': ['Birinci.', 'İkinci.'],
      'example': {
        'text': 'Örnek metni.',
        'candles': [
          [4000, 4300, 3900, 4200],
          [4200, 4200, 4200, 4200],
        ],
      },
      'task': {
        'question': 'Soru?',
        'options': ['A', 'B', 'C'],
        'answer': 2,
        'why': ['a', 'b', 'c'],
      },
      'real_life': 'Gerçekte farklıdır.',
    };

Matcher _rejects(String field) => throwsA(isA<LessonFormatException>()
    .having((e) => e.field, 'field', field)
    .having((e) => '$e', 'text', allOf(contains('ornek'), contains(field))));

/// Serves only [files]; like the real bundle it throws a [FlutterError] for
/// anything else.
class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);
  final Map<String, List<int>> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes == null) throw FlutterError('Unable to load asset: "$key".');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

List<int> _file(String title) =>
    utf8.encode(jsonEncode(_valid()..['title'] = title));

void main() {
  group('parseLesson', () {
    test('reads every field', () {
      final lesson = parseLesson(_valid(), _withNote);
      expect(lesson.id, 'ornek');
      expect(lesson.title, 'Başlık');
      expect(lesson.popup, 'Tek cümle.');
      expect(lesson.body, ['Birinci.', 'İkinci.']);
      expect(lesson.exampleText, 'Örnek metni.');
      expect(
        [for (final k in lesson.exampleCandles) (k.tMs, k.o, k.h, k.l, k.c)],
        [(0, 4000, 4300, 3900, 4200), (1, 4200, 4200, 4200, 4200)],
      );
      expect(lesson.task.question, 'Soru?');
      expect(lesson.task.options, ['A', 'B', 'C']);
      expect(lesson.task.answer, 2);
      expect(lesson.task.why, ['a', 'b', 'c']);
      expect(lesson.realLife, 'Gerçekte farklıdır.');
    });

    test('candles are optional, and so is a note the catalogue does not need',
        () {
      final json = _valid()..remove('real_life');
      (json['example'] as Map).remove('candles');
      final lesson = parseLesson(json, _withoutNote);
      expect(lesson.exampleCandles, isEmpty);
      expect(lesson.realLife, isNull);
    });

    test('accepts texts and paragraph counts at the limit', () {
      final lesson = parseLesson(
        _valid()
          ..['title'] = 'ş' * 40
          ..['popup'] = 'ş' * 160
          ..['body'] = List.filled(4, 'ş' * 280)
          ..['example'] = {'text': 'ş' * 280}
          ..['task'] = {
            'question': 'ş' * 280,
            'options': ['a' * 60, 'b' * 60, 'ş' * 60],
            'answer': 0,
            'why': List.filled(3, 'ş' * 280),
          }
          ..['real_life'] = 'ş' * 280,
        _withNote,
      );
      expect(lesson.title, hasLength(40));
      expect(lesson.popup, hasLength(160));
      expect(lesson.body, hasLength(4));
      expect(lesson.exampleText, hasLength(280));
      expect(lesson.task.question, hasLength(280));
      expect(lesson.task.options.last, hasLength(60));
      expect(lesson.task.why.last, hasLength(280));
      expect(lesson.realLife, hasLength(280));
    });

    // Description -> (field named by the error, how the file is broken).
    final broken = <String, (String, void Function(Map<String, dynamic>))>{
      'the id of another lesson': ('id', (j) => j['id'] = 'baska'),
      'no title': ('title', (j) => j.remove('title')),
      'a blank title': ('title', (j) => j['title'] = '  '),
      'a title that is not text': ('title', (j) => j['title'] = 5),
      'a title of 41 characters': ('title', (j) => j['title'] = 'a' * 41),
      'a pop-up of 161 characters': ('popup', (j) => j['popup'] = 'a' * 161),
      '1 paragraph': ('body', (j) => j['body'] = ['a']),
      '5 paragraphs': ('body', (j) => j['body'] = ['a', 'b', 'c', 'd', 'e']),
      'a body that is not a list': ('body', (j) => j['body'] = 'a'),
      'a paragraph of 281 characters': (
        'body[1]',
        (j) => j['body'] = ['a', 'b' * 281]
      ),
      'a blank paragraph': ('body[0]', (j) => j['body'] = ['', 'b']),
      'an unknown field': ('realLife', (j) => j['realLife'] = 'a'),
      'an unknown example field': (
        'example.candle',
        (j) => j['example']['candle'] = []
      ),
      'an unknown task field': ('task.hint', (j) => j['task']['hint'] = 'a'),
      'no example': ('example', (j) => j.remove('example')),
      'no example text': ('example.text', (j) => j['example'].remove('text')),
      'an empty candle list': (
        'example.candles',
        (j) => j['example']['candles'] = []
      ),
      'a candle of 3 values': (
        'example.candles[0]',
        (j) => j['example']['candles'] = [
              [4000, 4300, 3900]
            ]
      ),
      'a candle that is not in whole kurus': (
        'example.candles[0]',
        (j) => j['example']['candles'] = [
              [40.5, 4300, 3900, 4200]
            ]
      ),
      'a candle with a price of 0': (
        'example.candles[0]',
        (j) => j['example']['candles'] = [
              [4000, 4300, 0, 4200]
            ]
      ),
      'a low above the open': (
        'example.candles[1]',
        (j) => j['example']['candles'] = [
              [4000, 4300, 3900, 4200],
              [4000, 4300, 4100, 4200],
            ]
      ),
      'a high below the close': (
        'example.candles[0]',
        (j) => j['example']['candles'] = [
              [4000, 4100, 3900, 4200]
            ]
      ),
      'no task': ('task', (j) => j.remove('task')),
      'no question': ('task.question', (j) => j['task'].remove('question')),
      '2 options': (
        'task.options',
        (j) {
          j['task']['options'] = ['A', 'B'];
          j['task']['why'] = ['a', 'b'];
          j['task']['answer'] = 0;
        }
      ),
      'the same option twice': (
        'task.options',
        (j) => j['task']['options'] = ['A', 'B', 'A']
      ),
      'answer 3': ('task.answer', (j) => j['task']['answer'] = 3),
      'answer -1': ('task.answer', (j) => j['task']['answer'] = -1),
      'an answer that is text': (
        'task.answer',
        (j) => j['task']['answer'] = '1'
      ),
      'fewer explanations than options': (
        'task.why',
        (j) => j['task']['why'] = ['a', 'b']
      ),
      'no real life note': ('real_life', (j) => j.remove('real_life')),
      'an example text of 281 characters': (
        'example.text',
        (j) => j['example']['text'] = 'a' * 281
      ),
      'a question of 281 characters': (
        'task.question',
        (j) => j['task']['question'] = 'a' * 281
      ),
      'an option of 61 characters': (
        'task.options[1]',
        (j) => j['task']['options'] = ['A', 'b' * 61, 'C']
      ),
      'an explanation of 281 characters': (
        'task.why[2]',
        (j) => j['task']['why'] = ['a', 'b', 'c' * 281]
      ),
      'a real life note of 281 characters': (
        'real_life',
        (j) => j['real_life'] = 'a' * 281
      ),
      'a text that starts with a space': (
        'title',
        (j) => j['title'] = ' Başlık'
      ),
      'a text that ends with a line break': (
        'body[1]',
        (j) => j['body'] = ['Birinci.', 'İkinci.\n']
      ),
      'an option that ends with a space': (
        'task.options[0]',
        (j) => j['task']['options'] = ['A ', 'B', 'C']
      ),
      'a blank real life note': ('real_life', (j) => j['real_life'] = ' '),
    };
    broken.forEach((what, row) {
      test('rejects $what', () {
        final (field, breakIt) = row;
        final json = _valid();
        breakIt(json);
        expect(() => parseLesson(json, _withNote), _rejects(field));
      });
    });

    test('rejects a blank note even if the catalogue does not need one', () {
      expect(
        () => parseLesson(_valid()..['real_life'] = '', _withoutNote),
        _rejects('real_life'),
      );
    });

    test('rejects a file that is not an object', () {
      expect(() => parseLesson(['a'], _withNote), _rejects('file'));
    });
  });

  group('LessonLoader', () {
    const tr = 'assets/lessons/tr/ornek.json';
    const en = 'assets/lessons/en/ornek.json';

    test('loads the requested language', () async {
      final loader =
          LessonLoader(_FakeBundle({tr: _file('Türkçe'), en: _file('English')}));
      expect((await loader.load(_withNote, 'en')).title, 'English');
      expect((await loader.load(_withNote, 'tr')).title, 'Türkçe');
    });

    test('falls back to Turkish when the language has no file', () async {
      final loader = LessonLoader(_FakeBundle({tr: _file('Türkçe')}));
      expect((await loader.load(_withNote, 'en')).title, 'Türkçe');
    });

    test('throws when the Turkish fallback is broken', () async {
      final invalid = LessonLoader(_FakeBundle({tr: utf8.encode('{"id": ')}));
      await expectLater(invalid.load(_withNote, 'en'), _rejects('file'));
      final wrong = LessonLoader(_FakeBundle({tr: _file('a' * 41)}));
      await expectLater(wrong.load(_withNote, 'en'), _rejects('title'));
    });

    test('throws when there is no file at all', () async {
      final loader = LessonLoader(_FakeBundle({}));
      await expectLater(loader.load(_withNote, 'en'), _rejects('file'));
      await expectLater(loader.load(_withNote, 'tr'), _rejects('file'));
    });

    test('does not hide a broken file of the requested language', () async {
      final loader =
          LessonLoader(_FakeBundle({tr: _file('Türkçe'), en: _file('a' * 41)}));
      await expectLater(loader.load(_withNote, 'en'), _rejects('title'));
    });
  });
}

/// Reads the lesson texts from the app bundle.
///
/// One file per lesson and language: `assets/lessons/<language>/<id>.json`.
/// Parsing is strict, unlike the published market files: the texts ship with
/// the app, so an unknown field is a typo and not a newer version.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart' show AssetBundle;

import '../domain/lesson.dart';
import 'schema.dart' show Candle;

/// A lesson file is missing or breaks a rule. The message is written for the
/// author of the file.
class LessonFormatException implements Exception {
  LessonFormatException(this.lessonId, this.field, this.problem);

  final String lessonId;

  /// Path of the field, such as `task.why[2]`, or `file` for the whole file.
  final String field;
  final String problem;

  @override
  String toString() =>
      'LessonFormatException: lesson "$lessonId", $field: $problem';
}

const int _maxTitle = 40;
const int _maxPopup = 160;

/// Of a paragraph and of every other text without a limit of its own.
const int _maxText = 280;
const int _maxOption = 60;
const int _minParagraphs = 2;
const int _maxParagraphs = 4;
const int _optionCount = 3;

/// Reads the decoded JSON of a lesson file as the lesson [info].
///
/// Throws [LessonFormatException] if a field is missing, unknown or breaks a
/// rule.
Lesson parseLesson(Object? json, LessonInfo info) =>
    _LessonReader(info).read(json);

class _LessonReader {
  _LessonReader(this._info);

  final LessonInfo _info;

  Lesson read(Object? json) {
    final file = _object(json, 'file', const {
      'id', 'title', 'popup', 'body', 'example', 'task', 'real_life', //
    });
    if (file['id'] != _info.id) {
      _fail('id', 'must be "${_info.id}", as in the catalogue and file name');
    }
    final example = _object(file['example'], 'example', const {
      'text', 'candles', //
    });
    return Lesson(
      id: _info.id,
      title: _text(file['title'], 'title', max: _maxTitle),
      popup: _text(file['popup'], 'popup', max: _maxPopup),
      body: _body(file['body']),
      exampleText: _text(example['text'], 'example.text', max: _maxText),
      exampleCandles: example.containsKey('candles')
          ? _candles(example['candles'])
          : const [],
      task: _task(file['task']),
      realLife: file.containsKey('real_life') || _info.needsRealLife
          ? _text(file['real_life'], 'real_life', max: _maxText)
          : null,
    );
  }

  List<String> _body(Object? value) {
    final body = _texts(value, 'body', max: _maxText);
    if (body.length < _minParagraphs || body.length > _maxParagraphs) {
      _fail(
        'body',
        'must have $_minParagraphs to $_maxParagraphs paragraphs, '
            'has ${body.length}',
      );
    }
    return body;
  }

  LessonTask _task(Object? value) {
    final task = _object(value, 'task', const {
      'question', 'options', 'answer', 'why', //
    });
    final options = _texts(task['options'], 'task.options', max: _maxOption);
    if (options.length != _optionCount) {
      _fail('task.options',
          'must have $_optionCount options, has ${options.length}');
    }
    if (options.toSet().length != options.length) {
      _fail('task.options', 'must be different from each other');
    }
    final answer = task['answer'];
    if (answer is! int || answer < 0 || answer >= _optionCount) {
      _fail('task.answer',
          'must be the index of the right option, 0 to ${_optionCount - 1}');
    }
    final why = _texts(task['why'], 'task.why', max: _maxText);
    if (why.length != _optionCount) {
      _fail('task.why',
          'must have one explanation per option, has ${why.length}');
    }
    return LessonTask(
      question: _text(task['question'], 'task.question', max: _maxText),
      options: options,
      answer: answer,
      why: why,
    );
  }

  List<Candle> _candles(Object? value) {
    final rows = _list(value, 'example.candles');
    if (rows.isEmpty) {
      _fail('example.candles', 'must not be empty; leave the field out');
    }
    return List.unmodifiable([
      for (final (i, row) in rows.indexed)
        _candle(row, i, 'example.candles[$i]'),
    ]);
  }

  Candle _candle(Object? value, int index, String field) {
    if (value case [final int o, final int h, final int l, final int c]) {
      if (l <= 0) _fail(field, 'prices must be above 0');
      if (l > o || l > c || h < o || h < c) {
        _fail(field, 'low and high must enclose open and close');
      }
      return Candle(tMs: index, o: o, h: h, l: l, c: c);
    }
    _fail(field, 'must be [open, high, low, close] in whole kurus');
  }

  Map<String, dynamic> _object(
      Object? value, String field, Set<String> known) {
    if (value is! Map<String, dynamic>) {
      _fail(field, value == null ? 'is missing' : 'must be an object');
    }
    for (final key in value.keys) {
      if (!known.contains(key)) {
        _fail(field == 'file' ? key : '$field.$key', 'is not a known field');
      }
    }
    return value;
  }

  List<Object?> _list(Object? value, String field) => value is List
      ? value
      : _fail(field, value == null ? 'is missing' : 'must be a list');

  List<String> _texts(Object? value, String field, {required int max}) =>
      List.unmodifiable([
        for (final (i, item) in _list(value, field).indexed)
          _text(item, '$field[$i]', max: max),
      ]);

  String _text(Object? value, String field, {required int max}) {
    if (value is! String) {
      _fail(field, value == null ? 'is missing' : 'must be text');
    }
    if (value.trim().isEmpty) _fail(field, 'must not be empty');
    if (value.trim() != value) {
      _fail(field, 'must not start or end with white space');
    }
    final length = value.runes.length;
    if (length > max) {
      _fail(field, 'must have at most $max characters, has $length');
    }
    return value;
  }

  Never _fail(String field, String problem) =>
      throw LessonFormatException(_info.id, field, problem);
}

class LessonLoader {
  LessonLoader(this._bundle);

  final AssetBundle _bundle;

  static const String _fallbackLanguage = 'tr';

  /// The lesson in [languageCode], or in Turkish if that language has no file
  /// for it.
  ///
  /// Throws [LessonFormatException] if there is no file at all or the file
  /// found is broken. A broken translation is not replaced by the Turkish text.
  Future<Lesson> load(LessonInfo info, String languageCode) async {
    final Object? json;
    try {
      final source = await _read(info, languageCode) ??
          await _read(info, _fallbackLanguage);
      if (source == null) {
        throw LessonFormatException(info.id, 'file', 'does not exist');
      }
      json = jsonDecode(source);
    } on FormatException catch (e) {
      final at = e.offset == null ? '' : ' at character ${e.offset}';
      throw LessonFormatException(
          info.id, 'file', 'is not valid JSON$at: ${e.message}');
    }
    return parseLesson(json, info);
  }

  /// The titles of [lessons] by id, without those whose file is broken.
  Future<Map<String, String>> titles(
      Iterable<LessonInfo> lessons, String languageCode) async {
    final titles = <String, String>{};
    await Future.wait([
      for (final info in lessons)
        () async {
          try {
            titles[info.id] = (await load(info, languageCode)).title;
          } on LessonFormatException {
            // The caller sees that it is missing.
          }
        }(),
    ]);
    return titles;
  }

  /// Null if the bundle has no such file.
  Future<String?> _read(LessonInfo info, String languageCode) async {
    try {
      return await _bundle.loadString(
        'assets/lessons/$languageCode/${info.id}.json',
        cache: false,
      );
    } on FlutterError {
      return null;
    }
  }
}

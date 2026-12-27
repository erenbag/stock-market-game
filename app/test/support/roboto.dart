import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The font of Android, for tests of what fits on a screen: the letters of the
/// test font are about twice as wide. For `setUpAll`.
Future<void> loadRoboto() async {
  final fonts = Directory('${Platform.environment['FLUTTER_ROOT']}'
          '/bin/cache/artifacts/material_fonts')
      .listSync()
      .whereType<File>()
      // Their names are not in the same case everywhere.
      .where((f) => RegExp(r'[/\\]roboto-(regular|medium|bold)\.ttf$',
              caseSensitive: false)
          .hasMatch(f.path))
      .toList();
  expect(fonts, hasLength(3));
  final loader = FontLoader('Roboto');
  for (final font in fonts) {
    loader.addFont(font.readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

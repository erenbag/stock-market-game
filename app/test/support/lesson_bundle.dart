import 'dart:async';

import 'package:flutter/services.dart';

/// The app bundle, with ways to disturb the reading of lesson files.
class LessonBundle extends CachingAssetBundle {
  LessonBundle({this.broken = const {}});

  /// The lessons whose file is not valid.
  final Set<String> broken;

  /// A lesson in here is not read before its completer completes.
  final gates = <String, Completer<void>>{};

  /// The lessons that were asked for, in order.
  final asked = <String>[];

  @override
  Future<ByteData> load(String key) async {
    if (!key.startsWith('assets/lessons/')) return rootBundle.load(key);
    final id = key.split('/').last.replaceAll('.json', '');
    asked.add(id);
    await gates[id]?.future;
    return broken.contains(id)
        ? ByteData.sublistView(Uint8List.fromList([0x7b]))
        : rootBundle.load(key);
  }
}

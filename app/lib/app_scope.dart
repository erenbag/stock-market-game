import 'package:material_ui/material_ui.dart';

import 'market_controller.dart';

/// Provides the [MarketController] to the widget tree.
class AppScope extends InheritedNotifier<MarketController> {
  const AppScope({
    super.key,
    required MarketController controller,
    required super.child,
  }) : super(notifier: controller);

  static MarketController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this context');
    return scope!.notifier!;
  }
}

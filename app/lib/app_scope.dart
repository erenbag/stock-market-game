import 'package:material_ui/material_ui.dart';

import 'account_controller.dart';
import 'market_controller.dart';

/// Provides the [MarketController] and the [AccountController] to the widget
/// tree. A widget depends only on the one it asks for.
class AppScope extends StatelessWidget {
  const AppScope({
    super.key,
    required this.controller,
    this.account,
    required this.child,
  });

  final MarketController controller;

  /// Null only in tests of screens without an account.
  final AccountController? account;
  final Widget child;

  static MarketController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_MarketScope>();
    assert(scope != null, 'No AppScope above this context');
    return scope!.notifier!;
  }

  static AccountController accountOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_AccountScope>();
    assert(scope?.notifier != null, 'No AppScope with an account above this');
    return scope!.notifier!;
  }

  @override
  Widget build(BuildContext context) => _MarketScope(
        notifier: controller,
        child: _AccountScope(notifier: account, child: child),
      );
}

class _MarketScope extends InheritedNotifier<MarketController> {
  const _MarketScope({required super.notifier, required super.child});
}

class _AccountScope extends InheritedNotifier<AccountController> {
  const _AccountScope({required super.notifier, required super.child});
}

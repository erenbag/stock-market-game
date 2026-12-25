import 'package:material_ui/material_ui.dart';

import 'account_controller.dart';
import 'market_controller.dart';

/// The date and time that people read for an epoch-ms instant.
typedef ToLocal = DateTime Function(int ms);

/// In the time zone of the device.
DateTime deviceLocalTime(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

/// Provides the [MarketController] and the [AccountController] to the widget
/// tree. A widget depends only on the one it asks for.
class AppScope extends StatelessWidget {
  const AppScope({
    super.key,
    required this.controller,
    this.account,
    this.toLocal = deviceLocalTime,
    required this.child,
  });

  final MarketController controller;

  /// Null only in tests of screens without an account.
  final AccountController? account;
  final ToLocal toLocal;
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

  static ToLocal toLocalOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_LocalTimeScope>();
    assert(scope != null, 'No AppScope above this context');
    return scope!.toLocal;
  }

  @override
  Widget build(BuildContext context) => _MarketScope(
        notifier: controller,
        child: _AccountScope(
          notifier: account,
          child: _LocalTimeScope(toLocal: toLocal, child: child),
        ),
      );
}

class _MarketScope extends InheritedNotifier<MarketController> {
  const _MarketScope({required super.notifier, required super.child});
}

class _AccountScope extends InheritedNotifier<AccountController> {
  const _AccountScope({required super.notifier, required super.child});
}

class _LocalTimeScope extends InheritedWidget {
  const _LocalTimeScope({required this.toLocal, required super.child});

  final ToLocal toLocal;

  @override
  bool updateShouldNotify(_LocalTimeScope old) => old.toLocal != toLocal;
}

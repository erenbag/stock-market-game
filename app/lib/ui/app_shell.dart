import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../domain/lesson.dart';
import '../l10n/app_localizations.dart';
import 'away/away_window.dart';
import 'education/education_screen.dart';
import 'education/lesson_popup.dart';
import 'ledger/market_reset_dialog.dart';
import 'level/level_up_dialog.dart';
import 'monitor/monitor_screen.dart';
import 'office/office_screen.dart';
import 'profile/profile_screen.dart';
import 'theme.dart';
import 'tour/first_tour.dart';
import 'tour/guest_warning.dart';

class AppShell extends StatefulWidget {
  AppShell() : super(key: _key);

  /// There is one shell, below everything else on the navigator.
  static final _key = GlobalKey<_AppShellState>();

  /// Closes what is open above the shell and shows the lessons.
  static void openLessons(NavigatorState navigator) {
    navigator.popUntil((route) => route.isFirst);
    _key.currentState?._select(_AppShellState._learnTab);
  }

  /// Closes what is open above the shell and shows the portfolio; behind it is
  /// the office.
  static void openPortfolio(NavigatorState navigator) {
    navigator.popUntil((route) => route.isFirst);
    _key.currentState?._select(_AppShellState._officeTab);
    unawaited(navigator.push(monitorRoute(portfolio: true)));
  }

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _officeTab = 0;
  static const _learnTab = 1;

  int _index = 0;

  /// The lessons are not read from the disk before they are wanted.
  bool _learnOpened = false;

  /// Runs at every change of the account and of the tour. The windows come in
  /// this order, one at a time: market reset (or the first tour), guest warning,
  /// summary of the absence, new level, lesson. An open sheet makes them all
  /// wait.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = AppScope.accountOf(context);
    FirstTour.maybeOf(context);
    MarketResetWindow.accountChanged(context, account);
    GuestWarning.accountChanged(context, account);
    AwayWindow.accountChanged(context, account);
    LevelUpWindow.accountChanged(context, account);
    LessonOffers.retry(Navigator.of(context));
    if (!account.hasDividend) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(maybeShowLesson(context, LessonTrigger.dividendPaid));
      }
    });
  }

  void _select(int index) {
    if (index != _index) FirstTour.maybeOf(context)?.tabChanged();
    setState(() {
      _index = index;
      _learnOpened |= index == _learnTab;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          OfficeScreen(
            onOpenMonitor: () => Navigator.of(context).push(monitorRoute()),
          ),
          _learnOpened ? const EducationScreen() : const SizedBox.shrink(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.surface2,
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined), label: l10n.tabOffice),
          NavigationDestination(
              icon: const Icon(Icons.school_outlined), label: l10n.tabLearn),
          NavigationDestination(
              icon: const Icon(Icons.person_outline), label: l10n.tabProfile),
        ],
      ),
    );
  }
}

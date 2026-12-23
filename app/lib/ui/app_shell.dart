import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../domain/lesson.dart';
import '../l10n/app_localizations.dart';
import 'education/education_screen.dart';
import 'education/lesson_popup.dart';
import 'monitor/monitor_screen.dart';
import 'office/office_screen.dart';
import 'profile/profile_screen.dart';
import 'theme.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _learnTab = 1;

  int _index = 0;

  /// The lessons are not read from the disk before they are wanted.
  bool _learnOpened = false;

  /// Runs at every change of the account.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppScope.accountOf(context).hasDividend) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(maybeShowLesson(context, LessonTrigger.dividendPaid));
      }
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
        onDestinationSelected: (i) => setState(() {
          _index = i;
          _learnOpened |= i == _learnTab;
        }),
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

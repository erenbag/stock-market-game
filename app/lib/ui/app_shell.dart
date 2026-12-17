import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'education/education_placeholder.dart';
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
  int _index = 0;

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
          const EducationPlaceholder(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.surface2,
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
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

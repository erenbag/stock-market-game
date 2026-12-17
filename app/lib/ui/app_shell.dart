import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'monitor/monitor_screen.dart';
import 'office/office_screen.dart';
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
          _Placeholder(l10n.learnComingSoon),
          _Placeholder(l10n.profileTitle),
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

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Center(child: Text(text, style: AppText.body));
}

import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../theme.dart';

/// Stock detail. Task 10 builds the real screen; for now it shows the name.
/// The company id arrives as the route argument.
class StockScreen extends StatelessWidget {
  const StockScreen({super.key, required this.companyId});

  static const routeName = '/stock';

  final String companyId;

  @override
  Widget build(BuildContext context) {
    final universe = AppScope.of(context).snapshot?.universe;
    final matches =
        universe?.companies.where((c) => c.id == companyId) ?? const [];
    final name = matches.isEmpty ? companyId : matches.first.name;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        backgroundColor: AppColors.surface,
      ),
      body: Center(child: Text(name, style: AppText.title)),
    );
  }
}

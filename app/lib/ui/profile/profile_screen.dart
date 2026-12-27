import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../app_version.dart';
import '../../l10n/app_localizations.dart';
import '../level/level_names.dart';
import '../theme.dart';
import 'privacy_screen.dart';
import '../trade/sheet_widgets.dart';
import '../trade/trade_texts.dart';

/// Frame 40: level, language, data note, the privacy text and the app version.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.versionLoader = loadAppVersion});

  /// Injectable for tests; production reads the platform package info.
  final Future<AppVersion> Function() versionLoader;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Future<AppVersion> _version = widget.versionLoader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = AppScope.accountOf(context);
    final level = account.progress?.level;
    final block = account.tradeBlock(AppScope.of(context).nowMs());
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(l10n.profileTitle,
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
                const SizedBox(height: 16),
                if (block == TradeBlock.ledgerDamaged) ...[
                  ReasonBox(tradeBlockText(l10n, block!), block: block),
                  const SizedBox(height: 16),
                ],
                _InfoCard(
                    l10n.profileLevelLabel,
                    level == null
                        ? '—'
                        : l10n.profileLevelValue(
                            '$level', levelName(l10n, level))),
                const SizedBox(height: 8),
                _InfoCard(l10n.profileLanguageLabel, l10n.profileLanguageValue),
                const SizedBox(height: 8),
                _InfoCard(l10n.profileDataLabel, l10n.profileDataValue,
                    note: l10n.guestNote),
                const SizedBox(height: 8),
                const _PrivacyRow(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12, left: 16, right: 16),
            child: FutureBuilder<AppVersion>(
              future: _version,
              builder: (context, snap) {
                final v = snap.data;
                return Text(
                  v == null ? '' : l10n.profileVersion(v.name, v.build),
                  style: AppText.caption,
                  textAlign: TextAlign.center,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyRow extends StatelessWidget {
  const _PrivacyRow();

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: MergeSemantics(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const PrivacyScreen())),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(AppLocalizations.of(context)!.privacyTitle,
                          style: AppText.rowTitle),
                    ),
                    const Icon(Icons.chevron_right,
                        size: 20, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.label, this.value, {this.note});

  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.caption),
            const SizedBox(height: 2),
            Text(value, style: AppText.rowTitle),
            if (note case final note?) ...[
              const SizedBox(height: 8),
              Text(note, style: AppText.body),
            ],
          ],
        ),
      );
}

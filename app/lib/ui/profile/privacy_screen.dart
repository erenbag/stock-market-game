import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/game_config.g.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Frame 41: the privacy text. It is part of the app, so it needs no internet;
/// `web/gizlilik.html` has the same text and a test compares the two.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({
    super.key,
    this.controller = GameConfig.privacyController,
    this.contact = GameConfig.privacyContact,
    this.date = GameConfig.privacyDate,
  });

  /// Name of the data controller. Empty until it is given, like [contact] and
  /// [date]: the screen then says that the line is still to be filled in.
  /// `scripts/privacy_page.py --release` finds that.
  final String controller;
  final String contact;

  /// `2027-01-04`.
  final String date;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.privacyTitle, style: AppText.title),
        backgroundColor: AppColors.surface,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          // The app opens no links, so the address must be possible to copy.
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Section(l10n.privacySummaryTitle, [l10n.privacySummary]),
                _Section(l10n.privacyRecordTitle,
                    [l10n.privacyRecord, l10n.privacyRecordDeleted]),
                _Section(l10n.privacyFilesTitle,
                    [l10n.privacyFiles, l10n.privacyFilesLog]),
                _Section(l10n.privacyCrashTitle, [l10n.privacyCrash]),
                _Section(l10n.privacyTestersTitle, [l10n.privacyTesters]),
                _Section(l10n.privacyAgeTitle, [l10n.privacyAge]),
                _Section(l10n.privacyNoticeTitle, [l10n.privacyNotice]),
                _Section(l10n.privacyWhoTitle, [
                  l10n.privacyWho,
                  controller.isEmpty ? l10n.privacyPending : controller,
                  l10n.privacyWhoAddress,
                ]),
                _Section(l10n.privacyPurposeTitle,
                    [l10n.privacyPurpose, l10n.privacyPurposeMessages]),
                _Section(l10n.privacyTransferTitle,
                    [l10n.privacyTransfer, l10n.privacyTransferLimits]),
                _Section(l10n.privacyBasisTitle,
                    [l10n.privacyMethod, l10n.privacyBasis]),
                _Section(l10n.privacyRightsTitle, [
                  l10n.privacyRightsInfo,
                  l10n.privacyRightsChange,
                  l10n.privacyRightsHow,
                ]),
                _Section(l10n.privacyContactTitle,
                    [contact.isEmpty ? l10n.privacyPending : contact]),
                _Section(l10n.privacyWebTitle, [
                  l10n.privacyWeb,
                  '${GameConfig.dataBaseUrl}gizlilik.html',
                ]),
                _Section(l10n.privacyDateTitle, [
                  date.isEmpty
                      ? l10n.privacyPending
                      : DateFormat.yMMMMd(locale).format(DateTime.parse(date)),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
            ),
            for (final paragraph in paragraphs)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child:
                    Text(paragraph, style: AppText.body.copyWith(height: 1.45)),
              ),
          ],
        ),
      );
}

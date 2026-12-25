import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/change_label.dart';

/// A stock or a fund in its list. Screen readers hear one sentence.
class InstrumentRow extends StatelessWidget {
  const InstrumentRow({
    super.key,
    required this.id,
    required this.name,
    required this.caption,
    this.captionSemantics,
    required this.value,
    required this.bp,
    this.chart,
    this.lock,
    required this.onOpen,
  });

  final String id;
  final String name;

  /// Second line; only [captionSemantics] is read out.
  final String caption;
  final String? captionSemantics;

  /// Price or NAV, null when unknown.
  final String? value;

  /// Change in basis points, null when unknown.
  final int? bp;
  final Widget? chart;

  /// When it can be bought, if that is not yet.
  final String? lock;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final chart = this.chart;
    return Semantics(
      button: true,
      onTap: onOpen,
      label: [
        name,
        ?captionSemantics,
        ?lock,
        value ?? l10n.priceUnavailable,
        changeSemantics(l10n, bp, locale),
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('row-$id'),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.surface2)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: AppText.rowTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(caption,
                        style: AppText.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    if (lock case final lock?)
                      Row(
                        children: [
                          const Icon(Icons.lock_outline,
                              size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Expanded(child: Text(lock, style: AppText.caption)),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (chart != null) ...[chart, const SizedBox(width: 8)],
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(value ?? '—', style: AppText.rowTitle),
                  ChangeLabel(bp: bp, excludeSemantics: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

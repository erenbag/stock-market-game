import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/ledger/progress_store.dart';
import '../../data/lesson_loader.dart';
import '../../domain/lesson.dart';
import '../../l10n/app_localizations.dart';
import '../level/level_names.dart';
import '../level/level_sheet.dart';
import '../theme.dart';
import '../widgets/whole_text.dart';
import 'lesson_screen.dart';

/// "4/5 ders", or "5 ders" while it is unknown how many are done.
String lessonCount(
    AppLocalizations l10n, int level, ProgressState? progress) {
  final lessons = lessonCatalog.where((l) => l.level == level);
  if (progress == null) return l10n.learnCountUnknown('${lessons.length}');
  final done =
      lessons.where((l) => progress.lessonsDone.containsKey(l.id)).length;
  return l10n.learnCount('$done', '${lessons.length}');
}

/// Frame 23: the player's level and all lessons, open at every level.
class EducationScreen extends StatefulWidget {
  const EducationScreen({super.key});

  @override
  State<EducationScreen> createState() => _EducationScreenState();
}

class _EducationScreenState extends State<EducationScreen> {
  String? _language;

  /// By lesson id, without those whose file is broken; null while loading.
  Map<String, String>? _titles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (language == _language) return;
    _language = language;
    _loadTitles(language);
  }

  Future<void> _loadTitles(String language) async {
    final titles = await LessonLoader(DefaultAssetBundle.of(context))
        .titles(lessonCatalog, language);
    if (mounted && language == _language) setState(() => _titles = titles);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = AppScope.accountOf(context).progress;
    final titles = _titles;
    final next = progress == null
        ? null
        : lessonCatalog
            .where((l) => !progress.lessonsDone.containsKey(l.id))
            .firstOrNull;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Semantics(
            header: true,
            child: Text(l10n.tabLearn,
                style: AppText.title.copyWith(fontSize: 22)),
          ),
          const SizedBox(height: 16),
          _LevelCard(progress),
          if (titles != null)
            for (final level in {for (final l in lessonCatalog) l.level}) ...[
              _LevelHeading(
                  l10n.learnLevel('$level'), lessonCount(l10n, level, progress)),
              for (final info in lessonCatalog)
                if (info.level == level)
                  _LessonRow(
                    key: ValueKey('lesson-${info.id}'),
                    id: info.id,
                    title: titles[info.id] ?? l10n.lessonBroken,
                    isDone: progress?.lessonsDone.containsKey(info.id) ?? false,
                    isNext: info == next,
                  ),
            ],
        ],
      ),
    );
  }
}

/// Opens the level sheet once the level is known.
class _LevelCard extends StatelessWidget {
  const _LevelCard(this.progress);

  final ProgressState? progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = this.progress;
    final next = progress?.nextRule?.level;
    final card = Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.learnYourLevel, style: AppText.caption),
                Text(
                    progress == null
                        ? '—'
                        : l10n.learnLevelName('${progress.level}',
                            levelName(l10n, progress.level)),
                    style: AppText.rowTitle),
                if (next != null)
                  Text(l10n.learnNextLevel(levelName(l10n, next)),
                      style: AppText.caption),
              ],
            ),
          ),
          if (progress != null)
            const Icon(Icons.chevron_right,
                size: 20, color: AppColors.textMuted),
        ],
      ),
    );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: progress == null
            ? card
            : Semantics(
                button: true,
                child: InkWell(
                    onTap: () => showLevelSheet(context), child: card),
              ),
      ),
    );
  }
}

class _LevelHeading extends StatelessWidget {
  const _LevelHeading(this.level, this.count);

  final String level;
  final String count;

  @override
  Widget build(BuildContext context) {
    final style = AppText.body.copyWith(
        fontWeight: FontWeight.w500, color: AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: MergeSemantics(
        child: Semantics(
          header: true,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [Text(level, style: style), Text(count, style: style)],
          ),
        ),
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    super.key,
    required this.id,
    required this.title,
    required this.isDone,
    required this.isNext,
  });

  final String id;
  final String title;
  final bool isDone;

  /// The first lesson that is not done.
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (icon, color) = isDone
        ? (Icons.check, AppColors.up)
        : (
            Icons.circle_outlined,
            isNext ? AppColors.accent : AppColors.textMuted,
          );
    final note = isDone
        ? l10n.lessonDone
        : isNext
            ? l10n.lessonNext
            : null;
    return Padding(
      padding: EdgeInsets.only(top: isNext ? 4 : 0),
      child: Material(
        color: isNext ? AppColors.surface : Colors.transparent,
        shape: isNext
            ? RoundedRectangleBorder(
                side: const BorderSide(color: AppColors.accent),
                borderRadius: BorderRadius.circular(10))
            : const Border(bottom: BorderSide(color: AppColors.surface2)),
        clipBehavior: Clip.antiAlias,
        child: MergeSemantics(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => Navigator.pushNamed(context, LessonScreen.routeName,
                  arguments: id),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Row(
                    children: [
                      Icon(icon, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            WholeText(title, style: AppText.rowTitle),
                            if (note != null)
                              Text(note,
                                  style: AppText.caption.copyWith(color: color)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right,
                          size: 20, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

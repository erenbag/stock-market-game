import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../data/lesson_loader.dart';
import '../../domain/lesson.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/detail_parts.dart';
import '../widgets/whole_text.dart';
import 'education_screen.dart' show lessonCount;
import 'lesson_candles.dart';

/// Frame 24: the text of a lesson, its example and the mini task that completes
/// it. It needs neither internet nor an account to be read. The lesson id is
/// the route argument.
class LessonScreen extends StatefulWidget {
  const LessonScreen(this.id, {super.key});

  static const routeName = '/lesson';

  final String id;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late final LessonInfo? _info =
      lessonCatalog.where((l) => l.id == widget.id).firstOrNull;
  String? _language;

  /// Null in the result: the file is broken.
  Future<Lesson?>? _lesson;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final info = _info;
    final language = Localizations.localeOf(context).languageCode;
    if (info == null || language == _language) return;
    _language = language;
    _lesson = _load(info, language);
  }

  Future<Lesson?> _load(LessonInfo info, String language) async {
    try {
      return await LessonLoader(DefaultAssetBundle.of(context))
          .load(info, language);
    } on LessonFormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final info = _info;
    if (info == null) return DetailMessage(l10n.lessonNotFound);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DetailHeader(
                trailing: Text(l10n.learnLevel('${info.level}'),
                    style: AppText.caption)),
            Expanded(
              child: FutureBuilder(
                future: _lesson,
                builder: (context, result) {
                  if (result.connectionState != ConnectionState.done) {
                    return const SizedBox.shrink();
                  }
                  final lesson = result.data;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: lesson == null
                        ? Text(l10n.lessonBrokenBody, style: AppText.body)
                        : _LessonText(info, lesson),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _prose = TextStyle(fontSize: 14, height: 1.45, color: AppColors.text);

class _LessonText extends StatelessWidget {
  const _LessonText(this.info, this.lesson);

  final LessonInfo info;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Lesson(:exampleCandles, :realLife) = lesson;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: WholeText(lesson.title,
              style: AppText.title.copyWith(fontSize: 22)),
        ),
        const SizedBox(height: 16),
        for (final paragraph in lesson.body) ...[
          WholeText(paragraph, style: _prose),
          const SizedBox(height: 12),
        ],
        _Card(l10n.lessonExample, [
          if (exampleCandles.isNotEmpty) ...[
            LessonCandles(exampleCandles),
            const SizedBox(height: 12),
          ],
          WholeText(lesson.exampleText, style: _prose),
        ]),
        const SizedBox(height: 16),
        _Heading(l10n.lessonTask),
        _MiniTask(info, lesson.task),
        if (realLife != null) ...[
          const SizedBox(height: 16),
          _Card(l10n.lessonRealLife, [WholeText(realLife, style: _prose)]),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          header: true,
          child: Text(text,
              style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_Heading(title), ...children],
        ),
      );
}

/// Checks an answer as soon as it is tapped. A wrong one can be tried again;
/// the right one completes the lesson.
class _MiniTask extends StatefulWidget {
  const _MiniTask(this.info, this.task);

  final LessonInfo info;
  final LessonTask task;

  @override
  State<_MiniTask> createState() => _MiniTaskState();
}

class _MiniTaskState extends State<_MiniTask> {
  int? _answer;
  bool _saving = false;

  /// Why the last try to store the lesson failed, as it was then.
  TradeBlock? _notSaved;

  /// Whether there was an account that a lesson can be stored in.
  bool _couldSave = false;

  bool get _isRight => _answer == widget.task.answer;

  bool get _isDamaged =>
      AppScope.accountOf(context).tradeBlock(AppScope.of(context).nowMs()) ==
      TradeBlock.ledgerDamaged;

  /// Stores an answer that was given before there was an account, or while its
  /// ledger was damaged, once there is one that works. A failure after that is
  /// not tried again without the player.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final canSave =
        AppScope.accountOf(context).progress != null && !_isDamaged;
    final appeared = canSave && !_couldSave;
    _couldSave = canSave;
    if (appeared && _notSaved != null && !_saving) unawaited(_save());
  }

  void _choose(int option) {
    setState(() => _answer = option);
    if (_isRight) unawaited(_save());
  }

  Future<void> _save({bool again = false}) async {
    final market = AppScope.of(context);
    final account = AppScope.accountOf(context);
    setState(() => _saving = true);
    if (again) {
      // What the account waits for before it can open.
      if (market.snapshot == null || !market.clockSynced) {
        await market.refreshNow();
      }
      if (account.progress == null ||
          account.status == AccountStatus.storageError) {
        await account.retry();
      }
    }
    final saved = await account.completeLesson(widget.info.id);
    if (!mounted) return;
    setState(() {
      _saving = false;
      // Without progress the ledger was never opened; otherwise the write
      // failed.
      _notSaved = saved
          ? null
          : account.progress == null
              ? account.tradeBlock(market.nowMs()) ?? TradeBlock.loading
              : TradeBlock.storage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = AppScope.accountOf(context);
    final LessonTask(:question, :options, :why) = widget.task;
    final answer = _answer;
    final isDone =
        account.progress?.lessonsDone.containsKey(widget.info.id) ?? false;
    final hint = answer == null
        ? l10n.lessonTaskHint
        : _isRight
            ? null
            : l10n.lessonTaskAgain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WholeText(question,
            style: _prose.copyWith(fontWeight: FontWeight.w500)),
        const SizedBox(height: 12),
        for (final (i, option) in options.indexed) ...[
          _Option(
            text: option,
            why: i == answer ? why[i] : null,
            isRight: i == widget.task.answer,
            onTap: _isRight ? null : () => _choose(i),
          ),
          const SizedBox(height: 8),
        ],
        if (hint != null) Text(hint, style: AppText.caption),
        if (isDone) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                const Icon(Icons.check, color: AppColors.up, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      l10n.lessonCompleted(
                          '${widget.info.level}',
                          lessonCount(
                              l10n, widget.info.level, account.progress)),
                      style:
                          AppText.body.copyWith(fontWeight: FontWeight.w500)),
                ),
              ],
            ),
          ),
        ] else if (_notSaved case final reason?)
          ..._notSavedNote(
              l10n, _isDamaged ? TradeBlock.ledgerDamaged : reason),
      ],
    );
  }

  List<Widget> _notSavedNote(AppLocalizations l10n, TradeBlock reason) => [
        const SizedBox(height: 4),
        ReasonBox(switch (reason) {
          TradeBlock.storage => l10n.lessonNotSavedStorage,
          TradeBlock.ledgerDamaged => l10n.lessonNotSavedDamaged,
          TradeBlock.appOutdated => l10n.lessonNotSavedOutdated,
          _ => l10n.lessonNotSavedNoAccount,
        }, block: reason == TradeBlock.ledgerDamaged ? reason : null),
        if (reason != TradeBlock.appOutdated &&
            reason != TradeBlock.ledgerDamaged) ...[
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving ? null : () => unawaited(_save(again: true)),
            style: fillButtonStyle(),
            child: Text(l10n.offlineRetry),
          ),
        ],
      ];
}

/// One answer; once it is chosen, [why] says whether it is right.
class _Option extends StatelessWidget {
  const _Option({
    required this.text,
    required this.why,
    required this.isRight,
    required this.onTap,
  });

  final String text;
  final String? why;
  final bool isRight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final why = this.why;
    final (icon, color) = why == null
        ? (Icons.circle_outlined, AppColors.textMuted)
        : isRight
            ? (Icons.check, AppColors.up)
            : (Icons.close, AppColors.down);
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: color, width: why == null ? 1 : 2),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              button: true,
              enabled: onTap != null,
              selected: why != null,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: color, size: 20),
                      const SizedBox(width: 12),
                      Expanded(child: WholeText(text, style: AppText.body)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (why != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 0, 12, 12),
              child: Semantics(
                liveRegion: true,
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: isRight ? l10n.lessonRight : l10n.lessonWrong,
                      style:
                          TextStyle(fontWeight: FontWeight.w700, color: color)),
                  WholeText.span(' $why'),
                ]), style: AppText.body),
              ),
            ),
        ],
      ),
    );
  }
}

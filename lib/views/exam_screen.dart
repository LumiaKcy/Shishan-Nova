import '../models/models.dart';
import '../services/official_academic_reader.dart';
import 'official_academic_import.dart';

import 'package:flutter/material.dart';

import 'course_glyph.dart';

import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../models/exams.dart';
import '../theme/motion.dart';
import 'adaptive_layout.dart';
import 'components.dart';

class ExamScreen extends StatefulWidget {
  final CampusController controller;
  final bool embedded;
  final bool active;
  const ExamScreen({
    super.key,
    required this.controller,
    this.embedded = false,
    this.active = true,
  });
  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> {
  Exam? _selected;

  /// 被点的那一行在屏幕上的位置，详情从这里展开。
  Rect? _origin;

  void _open(BuildContext row, Exam exam) {
    final box = row.findRenderObject() as RenderBox;
    setState(() {
      _origin = box.localToGlobal(Offset.zero) & box.size;
      _selected = exam;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final result = c.examResult?.scope == c.examScope ? c.examResult : null;
      final exams = result?.exams ?? <Exam>[];
      final now = DateTime.now();
      if (_selected != null && !exams.contains(_selected)) _selected = null;
      return LayoutBuilder(
        builder: (context, available) {
          final expanded = available.maxWidth >= expandedWindowWidth;
          final body = SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= expandedWindowWidth;
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final fieldMax = (constraints.maxWidth - 40).clamp(
                  0.0,
                  double.infinity,
                );
                // 常规字号下学年、学期并排各占一半；字号放大后各占一行，避免截断。
                final fieldWidth = scale <= 1.3
                    ? ((fieldMax - 12) / 2).clamp(0.0, 280.0)
                    : fieldMax;
                // 选项本身已写明「学年 / 学期」，不再加浮动标签，避免标签悬在圆角色块外。
                final field = InputDecoration(
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  constraints: BoxConstraints(maxWidth: fieldWidth),
                );
                final list = ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (c.state.demo)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: StatusPill('演示考试 · 示例数据', tone: Tone.tertiary),
                      ),
                    Text(
                      '查询范围',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        DropdownButtonFormField<int>(
                          key: ValueKey('exam-year-${c.examScope.year}'),
                          initialValue: c.examScope.year,
                          isExpanded: true,
                          decoration: field,
                          items:
                              [
                                    if (c.state.demo || c.examScope.year == 0)
                                      0,
                                    ...{
                                      c.examScope.year,
                                      for (var i = 0; i < 6; i++)
                                        DateTime.now().year - i,
                                    }.where((y) => y != 0),
                                  ]
                                  .map(
                                    (y) => DropdownMenuItem(
                                      value: y,
                                      child: Text(
                                        y == 0 ? '全部学年' : '$y–${y + 1}',
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: c.state.busy
                              ? null
                              : (y) {
                                  if (y != null) {
                                    c.selectExamScope(
                                      ExamScope(y, c.examScope.semester),
                                    );
                                  }
                                },
                        ),
                        DropdownButtonFormField<int>(
                          key: ValueKey('exam-term-${c.examScope.semester}'),
                          initialValue: c.examScope.semester,
                          isExpanded: true,
                          decoration: field,
                          items: [
                            for (final s in [
                              if (c.state.demo || c.examScope.semester == 0) 0,
                              2,
                              1,
                            ])
                              DropdownMenuItem(
                                value: s,
                                child: Text(s == 0 ? '全部学期' : '第 $s 学期'),
                              ),
                          ],
                          onChanged: c.state.busy
                              ? null
                              : (s) {
                                  if (s != null) {
                                    c.selectExamScope(
                                      ExamScope(c.examScope.year, s),
                                    );
                                  }
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed:
                          c.state.busy ||
                              (!c.state.demo &&
                                  (c.examScope.year == 0 ||
                                      c.examScope.semester == 0))
                          ? null
                          : () => openOfficialAcademicImport(
                              context,
                              c,
                              OfficialAcademicPage.exams,
                              Term(c.examScope.year, c.examScope.semester),
                            ),
                      icon: const Icon(Icons.search_rounded),
                      label: Text(c.state.busy ? '正在查询…' : '查询考试'),
                    ),
                    if (c.state.busy)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(),
                      ),
                    const SizedBox(height: 20),
                    if (!c.state.demo &&
                        (c.examScope.year == 0 || c.examScope.semester == 0))
                      const Text('官方考试查询需要选择具体学年和学期。'),
                    Text(
                      c.examScope.label,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (result != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${c.state.demo
                              ? '演示'
                              : result.source == 'official'
                              ? '官方导入'
                              : '历史离线数据'} ${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(result.fetchedAt))} · ${exams.length} 场${exams.isEmpty ? '' : ' · 还有 ${result.remaining(now)} 场'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    if (result == null && !c.state.busy)
                      const EmptyState(
                        icon: Icons.event_note_rounded,
                        title: '查询你的考试安排',
                        subtitle: '选择学年与学期后查询。尚未公布的安排以学校后续通知为准。',
                      ),
                    if (result != null && exams.isEmpty)
                      const EmptyState(
                        icon: Icons.event_available_rounded,
                        title: '未查询到考试安排',
                        subtitle: '所选范围暂未返回考试记录，可能尚未公布；这不代表本学期没有考试。',
                      ),
                    for (var i = 0; i < exams.length; i++)
                      Builder(
                        builder: (row) => SegmentItem(
                          index: i,
                          count: exams.length,
                          color:
                              wide &&
                                  (_selected ?? exams.firstOrNull) == exams[i]
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : null,
                          onClick: () => _open(row, exams[i]),
                          child: Semantics(
                            selected:
                                wide &&
                                (_selected ?? exams.firstOrNull) == exams[i],
                            child: Opacity(
                              opacity: exams[i].finished(now) ? .6 : 1,
                              child: Row(
                                children: [
                                  CourseGlyph(exams[i].course),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                exams[i].course,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                            ),
                                            ...[
                                              const SizedBox(width: 8),
                                              StatusPill(
                                                exams[i].countdown(now) ??
                                                    '时间待定',
                                                tone: exams[i].inProgress(now)
                                                    ? Tone.primary
                                                    : exams[i].finished(now)
                                                    ? Tone.surface
                                                    : Tone.secondary,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          exams[i].time.isEmpty
                                              ? '时间暂未提供'
                                              : exams[i].time,
                                        ),
                                        Text(
                                          exams[i].room.isEmpty
                                              ? '地点暂未提供'
                                              : exams[i].room,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      '考试时间、地点和座位以学校最新安排为准。查询不会修改考试信息。',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                );
                if (!wide) {
                  final exam = _selected;
                  return ExpandFromRow(
                    origin: _origin,
                    list: ContentWidth(maxWidth: 720, child: list),
                    detail: exam == null
                        ? null
                        : ContentWidth(
                            maxWidth: 720,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.embedded)
                                  TextButton.icon(
                                    onPressed: () =>
                                        setState(() => _selected = null),
                                    icon: const Icon(Icons.arrow_back_rounded),
                                    label: const Text('返回考试列表'),
                                  ),
                                Expanded(
                                  child: ExamDetails(
                                    exam: exam,
                                    scope: result!.scope,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  );
                }
                final selected = _selected ?? exams.firstOrNull;
                return ContentWidth(
                  maxWidth: 1400,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: list),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 6,
                        child: selected == null
                            ? const Center(child: Text('查询后在这里查看考试详情'))
                            : ExamDetails(exam: selected, scope: result!.scope),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
          final compactDetail = !expanded && _selected != null;
          return PopScope(
            canPop: !widget.active || expanded || _selected == null,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && mounted && widget.active && !expanded) {
                setState(() => _selected = null);
              }
            },
            child: widget.embedded
                ? body
                : Scaffold(
                    appBar: AppBar(
                      title: Text(compactDetail ? '考试详情' : '考试信息'),
                      leading: compactDetail
                          ? IconButton(
                              tooltip: '返回考试列表',
                              icon: const Icon(Icons.arrow_back_rounded),
                              onPressed: () => setState(() => _selected = null),
                            )
                          : null,
                    ),
                    body: body,
                  ),
          );
        },
      );
    },
  );
}

class ExamDetails extends StatelessWidget {
  final Exam exam;
  final ExamScope scope;
  const ExamDetails({super.key, required this.exam, required this.scope});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(exam.course, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      Text(scope.label),
      if (exam.countdown(DateTime.now()) case final label?) ...[
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: StatusPill(label, tone: Tone.secondary),
        ),
      ],
      const SizedBox(height: 24),
      for (final field in [
        ('考试名称', exam.name),
        ('考试时间', exam.time),
        ('考试地点', exam.room),
        ('座位号', exam.seat),
        ('姓名', exam.studentName),
        ('学号', exam.studentId),
        ('班级', exam.className),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.$1,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 6),
              SelectableText(field.$2.isEmpty ? '暂未提供' : field.$2),
            ],
          ),
        ),
    ],
  );
}

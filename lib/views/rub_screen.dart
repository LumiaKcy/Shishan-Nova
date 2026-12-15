import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import '../controllers/service_request.dart';
import '../models/campus_services.dart';
import '../models/models.dart';
import '../services/official_course_search.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'schedule_editor.dart';
import 'service_components.dart';

class RubScreen extends StatefulWidget {
  final CampusController controller;
  const RubScreen({super.key, required this.controller});
  @override
  State<RubScreen> createState() => _RubScreenState();
}

class _RubScreenState extends State<RubScreen> {
  final _keyword = TextEditingController();
  final _search = ServiceRequest<List<RubCourse>>();
  final _detail = ServiceRequest<RubDetail>();
  RubCourse? _selected;
  String _searched = '';
  late Term _term = widget.controller.state.snapshot?.term ?? Term.current();
  static const _demo = RubCourse(
    code: 'DEMO-RUB-001',
    name: '植物学（示例）',
    teacher: '示例教师',
    classroom: '演示教学班',
    room: '三教 B203',
    weeks: '1-16周',
    weekday: '2',
    time: '第3-4节',
    year: '2026',
    semester: '1',
  );
  Future<void> _query() async {
    final text = _keyword.text.trim();
    if (text.isEmpty) {
      setState(() => _searched = '');
      _search.invalidate();
      return;
    }
    setState(() {
      _selected = null;
      _searched = text;
    });
    _detail.invalidate();
    final term = _term;
    await _search.run(
      () async => widget.controller.state.demo
          ? [_demo]
          : const OfficialCourseSearch().search(text, term),
    );
  }

  Future<void> _choose(RubCourse course) async {
    setState(() => _selected = course);
    _detail.invalidate();
    await _detail.run(
      () async => widget.controller.state.demo
          ? RubDetail(
              [course],
              [
                const RubArrangement(
                  '植物学（示例）',
                  '示例教师',
                  '三教 B203',
                  '1-16周',
                  2,
                  3,
                  2,
                ),
              ],
            )
          : RubDetail([course], course.arrangements),
    );
  }

  void _clearSelection() {
    setState(() => _selected = null);
    _detail.invalidate();
  }

  Future<void> _addToSchedule(
    RubCourse selectedCourse,
    Course? candidate, {
    String fallbackName = '',
    String fallbackTeacher = '',
    String fallbackRoom = '',
    String fallbackWeeks = '',
  }) async {
    if (candidate == null) {
      final draft = Course(
        name: fallbackName.isNotEmpty ? fallbackName : selectedCourse.name,
        room: fallbackRoom.isNotEmpty ? fallbackRoom : selectedCourse.room,
        teacher: fallbackTeacher.isNotEmpty
            ? fallbackTeacher
            : selectedCourse.teacher,
        day: 1,
        start: 1,
        length: 2,
        weeks: parseWeeks(
          fallbackWeeks.isNotEmpty ? fallbackWeeks : selectedCourse.weeks,
        ),
        courseCode: selectedCourse.courseNumber,
        manual: true,
      );
      final saved = await openCourseEditor(
        context,
        widget.controller,
        draft: draft,
        term: selectedCourse.parsedTerm,
      );
      if (saved && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已将「${draft.name}」加入个人课表')));
      }
      return;
    }

    final snapshot = widget.controller.state.snapshot;
    final parsedTerm = selectedCourse.parsedTerm;
    final termMismatch =
        snapshot != null &&
        (snapshot.tableAt != 0 || snapshot.courses.isNotEmpty) &&
        parsedTerm != null &&
        snapshot.term != parsedTerm;
    final conflicts = (snapshot?.courses ?? const <Course>[])
        .where((c) => candidate.conflictsWith(c))
        .toList();
    final days = ['一', '二', '三', '四', '五', '六', '日'];
    final notices = <String>[
      '星期${days[(candidate.day - 1).clamp(0, 6)]} · ${candidate.periods}',
      if (candidate.weeks.isNotEmpty) '第 ${candidate.weeks.join('、')} 周',
      if (candidate.room.isNotEmpty) '教室：${candidate.room}',
      if (termMismatch)
        '注意：该课程为 ${selectedCourse.termLabel}，与当前课表学期（${snapshot.term.label}）不同，仍会加入当前课表。',
      if (conflicts.isNotEmpty)
        '注意：与现有课程「${conflicts.map((c) => c.name).toSet().join('、')}」时间冲突。',
    ];

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('加入「${candidate.name}」'),
        content: Text(notices.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop('edit'),
            child: const Text('调整后保存'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('add'),
            child: const Text('加入课表'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      final saved = await openCourseEditor(
        context,
        widget.controller,
        draft: candidate,
        term: parsedTerm,
      );
      if (saved && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('已将「${candidate.name}」加入个人课表')));
      }
      return;
    }
    await widget.controller.addManualCourses(
      [candidate],
      term: parsedTerm,
      message: '已将「${candidate.name}」加入个人课表',
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已将「${candidate.name}」加入个人课表')));
    }
  }

  @override
  void dispose() {
    _keyword.dispose();
    _search.dispose();
    _detail.dispose();
    super.dispose();
  }

  Widget _details() {
    final course = _selected!, detail = _detail.value;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(course.name, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(course.termLabel),
        const SizedBox(height: 16),
        ServiceFeedback(
          request: _detail,
          retry: () => _choose(course),
          skeletonRows: 2,
          loadingLabel: '正在读取上课安排…',
        ),
        if (detail != null &&
            detail.courses.isEmpty &&
            detail.arrangements.isEmpty)
          const EmptyState(
            icon: Icons.event_busy_outlined,
            title: '暂无上课安排',
            subtitle: '接口未返回该教学班的安排，可稍后刷新。',
          ),
        if (detail != null) ...[
          if (course.sourceSchedule.isNotEmpty)
            ServiceField('学校原始排课', course.sourceSchedule),
          for (final row in detail.courses)
            Card.filled(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ServiceField('教师', row.teacher),
                    ServiceField('教室', row.room),
                    ServiceField('星期与时间', '${row.dayLabel} ${row.time}'.trim()),
                    ServiceField('周次', row.weeks),
                    ServiceField('教学班', row.classroom),
                    if (detail.arrangements.isEmpty) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => _addToSchedule(
                          row,
                          row.toCourse(),
                          fallbackName: row.name,
                          fallbackTeacher: row.teacher,
                          fallbackRoom: row.room,
                          fallbackWeeks: row.weeks,
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 18),
                        label: const Text('加入个人课表'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (detail.arrangements.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('节次安排', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final row in detail.arrangements)
              Card.outlined(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.schedule,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${serviceValue(row.room)} · ${serviceValue(row.teacher)}',
                      ),
                      Text('周次：${serviceValue(row.weeks)}'),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => _addToSchedule(
                          course,
                          row.toCourse(fallback: course),
                          fallbackName: row.name,
                          fallbackTeacher: row.teacher,
                          fallbackRoom: row.room,
                          fallbackWeeks: row.weeks,
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 18),
                        label: const Text('加入个人课表'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
        const SizedBox(height: 16),
        const Text(
          '课程安排以教学单位为准。旁听请先征得任课教师同意，实验等课程可能不适合旁听。',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_search, _detail]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, available) {
        final wide = available.maxWidth >= expandedWindowWidth,
            compactDetail = !wide && _selected != null;
        final list = ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: _keyword,
              decoration: const InputDecoration(
                labelText: '搜索课程',
                hintText: '课程名称或课程号',
                prefixIcon: Icon(Icons.search_rounded),
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _query(),
              onChanged: (_) {
                _search.invalidate();
                _clearSelection();
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => TermPickerDialog(
                  currentTerm: _term,
                  onSelect: (term) {
                    if (term == _term) return;
                    setState(() {
                      _term = term;
                      _selected = null;
                      _searched = '';
                    });
                    _search.invalidate();
                    _detail.invalidate();
                  },
                ),
              ),
              icon: const Icon(Icons.event_note_rounded),
              label: Text(_term.label),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _query,
              icon: const Icon(Icons.search_rounded),
              label: Text(_search.busy ? '重新搜索' : '搜索课程'),
            ),
            ServiceFeedback(
              request: _search,
              retry: _query,
              loadingLabel: '正在查询学校公开课表…',
            ),
            if (_search.value != null)
              Text(
                '“$_searched” · 学校上课信息 · ${_search.value!.length} 个教学班',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            if ((_search.value?.length ?? 0) >= 100)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('学校查询最多显示前 100 条，可输入更具体的名称缩小范围。'),
              ),
            if (_search.value?.isEmpty == true)
              const EmptyState(
                icon: Icons.search_off_rounded,
                title: '没有找到课程',
                subtitle: '试试更短的课程名称或其他关键词。',
              ),
            for (final course in _search.value ?? <RubCourse>[])
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Card.filled(
                  color: _selected == course
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : null,
                  child: ListTile(
                    title: Text(course.name),
                    subtitle: Text(
                      '${course.termLabel}\n${serviceValue(course.teacher)} · ${serviceValue(course.room)}\n${course.dayLabel} ${course.time} · ${course.weeks}',
                    ),
                    isThreeLine: false,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _choose(course),
                  ),
                ),
              ),
            if (!_search.requested)
              const EmptyState(
                icon: Icons.menu_book_rounded,
                title: '找一门想听的课',
                subtitle: '输入关键词查询学校公开排课，点击结果查看完整上课安排。',
              ),
          ],
        );
        return PopScope(
          canPop: !compactDetail,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && mounted) _clearSelection();
          },
          child: ServiceFrame(
            title: compactDetail ? '课程安排' : '蹭课',
            demo: widget.controller.state.demo,
            leading: compactDetail
                ? IconButton(
                    tooltip: '返回课程搜索',
                    onPressed: _clearSelection,
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                : null,
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 5, child: list),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 6,
                        child: _selected == null
                            ? const Center(child: Text('选择课程查看上课安排'))
                            : _details(),
                      ),
                    ],
                  )
                : compactDetail
                ? _details()
                : list,
          ),
        );
      },
    ),
  );
}

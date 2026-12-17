import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../theme/motion.dart';
import '../models/models.dart';
import '../services/calendar_export.dart';
import '../services/exam_slots.dart';
import '../services/school_calendar.dart';
import '../theme/theme.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'course_glyph.dart';
import 'course_catalog_screen.dart';
import 'platform_import_screen.dart';
import 'schedule_editor.dart';
import 'schedule_widget_screen.dart';
import 'school_calendar_screen.dart';
import 'official_timetable_screen.dart';

class ScheduleScreen extends StatefulWidget {
  final CampusController controller;

  const ScheduleScreen({super.key, required this.controller});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late int _selectedWeek;
  Term _pendingTerm = Term.current();
  bool _showOthers = false;
  Timer? _clockTimer;
  int? _activePeriod;
  bool _importing = false;

  DateTime? _teachingStart(Snapshot? snapshot) =>
      snapshot?.startDate ??
      (snapshot?.tableSource == 'official'
          ? recommendedTeachingStart(snapshot!.term)
          : null);

  int? _weekToLocate(Snapshot? snapshot) =>
      currentWeek(_teachingStart(snapshot));

  @override
  void initState() {
    super.initState();
    final snapshot = widget.controller.state.snapshot;
    _selectedWeek = _weekToLocate(snapshot) ?? 1;
    _activePeriod = currentPeriod();

    _clockTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        final p = currentPeriod();
        if (p != _activePeriod) {
          setState(() => _activePeriod = p);
        }
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  /// 箭头、滑动和「回到本周」都走这里，换到新的一周时轻震一次。
  void _selectWeek(int week) {
    if (week == _selectedWeek) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedWeek = week);
  }

  Future<void> _importTimetable(Term term) async {
    if (_importing || widget.controller.state.busy) return;
    if (widget.controller.state.demo) {
      widget.controller.query(term, true);
      return;
    }
    setState(() => _importing = true);
    try {
      final account = widget.controller.accountUsername;
      final raw = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => OfficialTimetableScreen(term: term, account: account),
        ),
      );
      if (!mounted || raw == null) return;
      if (account != widget.controller.accountUsername) {
        throw ApiException('本机账号已变化，请重新导入课表');
      }
      await widget.controller.saveOfficialTimetable(raw, term);
      HapticFeedback.successNotification();
      if (mounted) {
        setState(
          () => _selectedWeek =
              _weekToLocate(widget.controller.state.snapshot) ?? 1,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e is ApiException ? e.message : '课表导入未完成，已保留原数据。'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _confirmClearManual() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空手动添加的课程'),
        content: const Text('仅清除手动添加和从蹭课加入的课程，保留教务导入课程。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.clearManualCourses();
    }
  }

  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空全部课程'),
        content: const Text('将清除当前课表中的所有课程（含导入与手动课程），后续可重新导入或手动添加。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.clearAllCourses();
    }
  }

  void _showCourseSheet(
    Course primary,
    bool isThisWeek,
    List<Course> weekCourses,
    List<Course> otherWeekCourses,
  ) {
    final days = ['一', '二', '三', '四', '五', '六', '日'];
    final related = <(Course, bool)>[
      (primary, isThisWeek),
      for (final c in weekCourses)
        if (!identical(c, primary) && c.conflictsWith(primary)) (c, true),
      for (final c in otherWeekCourses)
        if (!identical(c, primary) &&
            c.day == primary.day &&
            c.start < primary.start + primary.length &&
            primary.start < c.start + c.length)
          (c, false),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: related.length > 1 ? 0.68 : 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return ListView.separated(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              itemCount: related.length,
              separatorBuilder: (_, _) => const Divider(height: 28),
              itemBuilder: (context, index) {
                final (course, activeThisWeek) = related[index];
                final times = courseTime(course);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CourseGlyph(course.name, size: 50),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                course.name,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (!activeThisWeek)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 4),
                                      child: StatusPill(
                                        '本周不上课',
                                        tone: Tone.surface,
                                      ),
                                    ),
                                  if (course.manual)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 4),
                                      child: StatusPill(
                                        '手动课程',
                                        tone: Tone.secondary,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _DetailRow(
                      icon: Icons.schedule_rounded,
                      title:
                          '星期${days[(course.day - 1).clamp(0, 6)]} · ${course.periods}',
                      subtitle: times != null
                          ? '${times[0]} – ${times[1]}'
                          : '',
                    ),
                    _DetailRow(
                      icon: Icons.place_rounded,
                      title: course.room.isNotEmpty ? course.room : '教室待定',
                    ),
                    _DetailRow(
                      icon: Icons.person_rounded,
                      title: course.teacher.isNotEmpty
                          ? course.teacher
                          : '教师未标注',
                    ),
                    _DetailRow(
                      icon: Icons.date_range_rounded,
                      title: course.weeks.isNotEmpty
                          ? '第 ${course.weeks.join('、')} 周'
                          : '全部周次',
                      subtitle: '上课周次',
                    ),
                    _DetailRow(
                      icon: Icons.assignment_rounded,
                      title: course.assessment.isNotEmpty
                          ? course.assessment
                          : '暂未提供',
                      subtitle: '考核形式',
                    ),
                    _DetailRow(
                      icon: Icons.school_rounded,
                      title: course.credit != null
                          ? '${course.credit} 学分'
                          : '暂无学分信息',
                      subtitle: '学分',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            openCourseEditor(
                              this.context,
                              widget.controller,
                              existing: course,
                            );
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('编辑'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            showCourseColorPicker(
                              this.context,
                              widget.controller,
                              course.name,
                            );
                          },
                          icon: const Icon(Icons.palette_outlined, size: 18),
                          label: const Text('配色'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.of(sheetContext).pop();
                            final confirm = await showDialog<bool>(
                              context: this.context,
                              builder: (dc) => AlertDialog(
                                title: const Text('删除课程安排'),
                                content: Text(
                                  '确定删除「${course.name}（星期${days[(course.day - 1).clamp(0, 6)]} ${course.periods}）」吗？',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dc).pop(false),
                                    child: const Text('取消'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.of(dc).pop(true),
                                    child: const Text('删除'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              await widget.controller.deleteCourse(course);
                            }
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          label: Text(
                            '删除',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  void _showExamSheet(
    ExamSlot slot,
    List<Course> courses,
    List<ExamSlot> exams,
  ) {
    final exam = slot.exam;
    const days = ['一', '二', '三', '四', '五', '六', '日'];
    final sameTime = [
      for (final c in courses)
        if (slot.overlaps(c.day, c.start, c.length)) c,
    ];
    final otherExams = [
      for (final e in exams)
        if (!identical(e, slot) && slot.overlaps(e.day, e.start, e.length)) e,
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          20,
          24,
          20 + MediaQuery.paddingOf(sheetContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CourseGlyph(exam.course, size: 50),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exam.course,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusPill(
                            exam.name.isEmpty ? '考试' : exam.name,
                            tone: Tone.tertiary,
                          ),
                          if (exam.countdown(DateTime.now()) case final label?)
                            StatusPill(label, tone: Tone.surface),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _DetailRow(
              icon: Icons.schedule_rounded,
              title:
                  '${DateFormat('M 月 d 日').format(exam.start!)} 星期${days[slot.day - 1]} · ${slot.time}',
              subtitle: slot.aligned
                  ? '第 ${slot.week} 周 · ${slot.periods}'
                  : '第 ${slot.week} 周 · 与上课节次不一致，课表中显示在最近的${slot.periods}',
            ),
            _DetailRow(
              icon: Icons.place_rounded,
              title: exam.room.isEmpty ? '地点暂未提供' : exam.room,
            ),
            _DetailRow(
              icon: Icons.event_seat_rounded,
              title: exam.seat.isEmpty ? '座位号暂未提供' : '座位号 ${exam.seat}',
            ),
            for (final other in otherExams)
              _DetailRow(
                icon: Icons.warning_amber_rounded,
                title: '${other.exam.course} · ${other.time}',
                subtitle: '相近时段的另一场考试',
              ),
            for (final course in sameTime)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showCourseSheet(course, true, courses, const []);
                },
                child: _DetailRow(
                  icon: Icons.menu_book_rounded,
                  title: course.name,
                  subtitle: '同一时段的课程 · ${course.periods}，点按查看',
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '以学校最新通知为准',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _exportCalendar() {
    final snapshot = widget.controller.state.snapshot;
    if (snapshot == null || snapshot.startDate == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先设置第 1 教学周的周一日期，才能导出日历。')));
      return;
    }

    final ics = buildIcs(
      courses: snapshot.courses,
      startDate: snapshot.startDate!,
      termLabel: snapshot.term.label,
    );

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.event_available_rounded),
              SizedBox(width: 8),
              Text('导出到日历'),
            ],
          ),
          content: Text(
            '将生成 ${ics.events} 个日程（${ics.courses} 门次课程 × 上课周次），含课前 15 分钟提醒，保存为 .ics 文件。\n\n时间按华农作息参考表计算。重复导入可能产生重复日程。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.of(context).pop();
                final filename =
                    '狮山课表-${snapshot.term.year}-${snapshot.term.year + 1}-${snapshot.term.semester}.ics';
                await shareIcsFile(ics.text, filename);
              },
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('分享 / 用日历打开'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final snapshot = state.snapshot;
    final thisWeek = currentWeek(snapshot?.startDate);
    final weekToLocate = _weekToLocate(snapshot);
    final imported =
        snapshot != null &&
        (snapshot.tableAt != 0 || snapshot.courses.isNotEmpty);
    final days = ['一', '二', '三', '四', '五', '六', '日'];
    final now = DateTime.now();
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!imported) {
      final term = snapshot?.term ?? _pendingTerm;
      return ListView(
        padding: withBottomInset(context, const EdgeInsets.all(16)),
        children: [
          ListTile(
            title: const Text('学期'),
            subtitle: Text(term.label),
            trailing: const Icon(Icons.arrow_drop_down_rounded),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: cs.outlineVariant),
            ),
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => TermPickerDialog(
                  currentTerm: term,
                  onSelect: (t) {
                    setState(() => _pendingTerm = t);
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ).copyWith(shape: AppTheme.buttonShape(16)),
              onPressed: state.busy || _importing
                  ? null
                  : () => _importTimetable(term),
              icon: const Icon(Icons.sync_rounded),
              label: Text(state.busy ? '正在同步…' : '导入所选学期课表'),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ).copyWith(shape: AppTheme.buttonShape(16)),
            onPressed: () =>
                openCourseEditor(context, widget.controller, term: term),
            icon: const Icon(Icons.add_rounded),
            label: const Text('手动添加课程'),
          ),
          const SizedBox(height: 28),
          EmptyState(icon: Icons.calendar_month_rounded, title: '尚未导入课表'),
        ],
      );
    }

    List<Course> coursesIn(int week) =>
        snapshot.courses.where((c) => c.active(week)).toList();
    List<Course> othersIn(int week) => _showOthers
        ? snapshot.courses.where((c) => !c.active(week)).toList()
        : <Course>[];
    final exams = examSlots(
      widget.controller.examResult?.exams ?? const [],
      _teachingStart(snapshot),
    );
    List<ExamSlot> examsIn(int week) =>
        exams.where((e) => e.week == week).toList();
    final hasManual = snapshot.courses.any((c) => c.manual);
    final bgPath = widget.controller.scheduleBgPath;
    final hasBgFile =
        bgPath != null && bgPath.isNotEmpty && File(bgPath).existsSync();

    return LayoutBuilder(
      builder: (context, box) {
        // 横屏手机宽而矮，固定表头会挤掉课程，仍用整页滚动的手机布局。
        final wide = box.maxWidth >= mediumWindowWidth && box.maxHeight >= 480;

        final weekdays = Padding(
          padding: EdgeInsets.only(
            left: 8 + (wide ? _widePeriodColWidth : _periodColWidth),
            right: 8,
            top: wide ? 4 : 8,
            bottom: 4,
          ),
          child: Row(
            children: List.generate(7, (i) {
              final isToday =
                  (snapshot.startDate != null &&
                  thisWeek == _selectedWeek &&
                  now.weekday == i + 1);
              final dateStr = snapshot.startDate != null
                  ? DateFormat('M/d').format(
                      snapshot.startDate!.add(
                        Duration(days: (_selectedWeek - 1) * 7 + i),
                      ),
                    )
                  : null;

              return Expanded(
                child: AnimatedContainer(
                  duration: Motion.time(context, Motion.effectsTime),
                  curve: Motion.effectsCurve,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 4 : 0,
                    vertical: wide ? 7 : 4,
                  ),
                  decoration: BoxDecoration(
                    color: isToday
                        ? cs.primary
                        : cs.primary.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: wide
                      ? _WideDayLabel(
                          day: '周${days[i]}',
                          date: dateStr,
                          today: isToday,
                        )
                      : Column(
                          children: [
                            Text(
                              days[i],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isToday
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isToday ? cs.onPrimary : cs.onSurface,
                              ),
                            ),
                            if (dateStr != null)
                              Text(
                                dateStr,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isToday
                                      ? cs.onPrimary
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                ),
              );
            }),
          ),
        );

        _ScheduleGridWidget grid({double? rowHeight}) => _ScheduleGridWidget(
          wide: wide,
          rowHeight: rowHeight ?? _rowHeight,
          today: snapshot.startDate != null && thisWeek != null
              ? (thisWeek, now.weekday)
              : null,
          week: _selectedWeek,
          onWeekChanged: _selectWeek,
          coursesIn: coursesIn,
          otherCoursesIn: othersIn,
          examsIn: examsIn,
          onExamClick: (slot) =>
              _showExamSheet(slot, coursesIn(slot.week), examsIn(slot.week)),
          activePeriod: _activePeriod,
          courseOpacity: widget.controller.courseBlockOpacity,
          toneForCourse: widget.controller.toneForCourse,
          onCourseClick: (course, isThisWeek, week) => _showCourseSheet(
            course,
            isThisWeek,
            coursesIn(week),
            othersIn(week),
          ),
        );

        final previous = IconButton.filledTonal(
          tooltip: '上一周',
          onPressed: _selectedWeek > 1
              ? () => _selectWeek(_selectedWeek - 1)
              : null,
          icon: const Icon(Icons.chevron_left_rounded),
        );
        final next = IconButton.filledTonal(
          tooltip: '下一周',
          onPressed: _selectedWeek < _weekCount
              ? () => _selectWeek(_selectedWeek + 1)
              : null,
          icon: const Icon(Icons.chevron_right_rounded),
        );
        final away = weekToLocate != null && weekToLocate != _selectedWeek;

        // ─── Week Controls ───
        final controls = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              previous,
              Flexible(
                flex: wide ? 0 : 1,
                fit: wide ? FlexFit.loose : FlexFit.tight,
                child: SizedBox(
                  width: wide ? 136 : null,
                  child: Column(
                    children: [
                      Text(
                        '第 $_selectedWeek 周',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                      Text(
                        snapshot.startDate != null
                            ? '${DateFormat('M.d').format(snapshot.startDate!.add(Duration(days: (_selectedWeek - 1) * 7)))} – ${DateFormat('M.d').format(snapshot.startDate!.add(Duration(days: (_selectedWeek - 1) * 7 + 6)))}'
                            : weekToLocate == _selectedWeek
                            ? '按校历定位'
                            : '手动选周',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              next,
              if (wide) ...[
                const SizedBox(width: 12),
                if (away)
                  TextButton.icon(
                    onPressed: () => _selectWeek(weekToLocate),
                    icon: const Icon(Icons.today_rounded, size: 18),
                    label: const Text('回到本周'),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: '添加课程',
                  onPressed: () => openCourseEditor(
                    context,
                    widget.controller,
                    term: snapshot.term,
                  ),
                  icon: const Icon(Icons.add_rounded),
                ),
              ] else if (away)
                IconButton(
                  tooltip: '回到本周',
                  onPressed: () => _selectWeek(weekToLocate),
                  icon: const Icon(Icons.today_rounded),
                ),
              IconButton(
                tooltip: '刷新课表',
                onPressed: state.busy || _importing
                    ? null
                    : () => _importTimetable(snapshot.term),
                icon: const Icon(Icons.sync_rounded),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (val) {
                  switch (val) {
                    case 'addCourse':
                      openCourseEditor(
                        context,
                        widget.controller,
                        term: snapshot.term,
                      );
                      break;
                    case 'appearance':
                      showScheduleAppearanceSheet(context, widget.controller);
                      break;
                    case 'term':
                      showDialog(
                        context: context,
                        builder: (context) => TermPickerDialog(
                          currentTerm: snapshot.term,
                          onSelect: _importTimetable,
                        ),
                      );
                      break;
                    case 'toggleOthers':
                      setState(() => _showOthers = !_showOthers);
                      break;
                    case 'schoolCalendar':
                      openSchoolCalendar(context);
                      break;
                    case 'startDate':
                      showDialog(
                        context: context,
                        builder: (context) => TeachingStartDialog(
                          term: snapshot.term,
                          currentDate: snapshot.startDate,
                          onSave: (d) => widget.controller.setTeachingStart(d),
                        ),
                      );
                      break;
                    case 'export':
                      _exportCalendar();
                      break;
                    case 'widgets':
                      openScheduleWidgets(context, widget.controller);
                      break;
                    case 'catalog':
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CourseCatalogScreen(
                            controller: widget.controller,
                          ),
                        ),
                      );
                      break;
                    case 'platform':
                      openPlatformImport(context, widget.controller);
                      break;
                    case 'clearManual':
                      _confirmClearManual();
                      break;
                    case 'clearAll':
                      _confirmClearAll();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'addCourse',
                    child: Row(
                      children: [
                        Icon(Icons.add_rounded, size: 18),
                        SizedBox(width: 8),
                        Text('手动添加课程'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'appearance',
                    child: Row(
                      children: [
                        Icon(Icons.wallpaper_rounded, size: 18),
                        SizedBox(width: 8),
                        Text('课表外观与背景'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'term',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('选择学期'),
                        Text(
                          snapshot.term.label,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CheckedPopupMenuItem(
                    value: 'toggleOthers',
                    checked: _showOthers,
                    child: const Text('显示非本周课程'),
                  ),
                  const PopupMenuItem(
                    value: 'schoolCalendar',
                    child: Text('查看校历'),
                  ),
                  PopupMenuItem(
                    value: 'startDate',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('设置开学日期'),
                        Text(
                          snapshot.startDate != null
                              ? DateFormat('yyyy-MM-dd')
                                    .format(snapshot.startDate!)
                              : '尚未设置',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(value: 'catalog', child: Text('学期课程清单')),
                  const PopupMenuItem(
                    value: 'platform',
                    child: Row(
                      children: [
                        Icon(Icons.fact_check_rounded, size: 18),
                        SizedBox(width: 8),
                        Text('补充考核方式与学分'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'widgets',
                    child: Row(
                      children: [
                        Icon(Icons.widgets_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('桌面小部件'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'export',
                    child: Row(
                      children: [
                        Icon(Icons.event_available_rounded, size: 18),
                        SizedBox(width: 8),
                        Text('导出到日历 (.ics)'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  if (hasManual)
                    const PopupMenuItem(
                      value: 'clearManual',
                      child: Row(
                        children: [
                          Icon(Icons.layers_clear_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('清空手动课程'),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: 'clearAll',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_sweep_outlined,
                          size: 18,
                          color: cs.error,
                        ),
                        const SizedBox(width: 8),
                        Text('清空全部课程', style: TextStyle(color: cs.error)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        // ─── Missing Start Date Banner ───
        final banner = snapshot.startDate != null
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Material(
                  color: cs.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => TeachingStartDialog(
                          term: snapshot.term,
                          currentDate: snapshot.startDate,
                          onSave: (d) => widget.controller.setTeachingStart(d),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: cs.onTertiaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '设置开学日期后显示本周与日期',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

        Widget onBackground(Widget board) => !hasBgFile
            ? board
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    fit: wide ? StackFit.expand : StackFit.loose,
                    children: [
                      Positioned.fill(
                        child: Image.file(
                          File(bgPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      Positioned.fill(
                        child: ColoredBox(
                          color: cs.surface.withValues(
                            alpha: isDark ? 0.68 : 0.62,
                          ),
                        ),
                      ),
                      board,
                    ],
                  ),
                ),
              );

        // ─── Timestamp Caption ───
        final caption = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            '更新于 ${DateFormat('MM.dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(snapshot.tableAt))}',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        );

        if (!wide) {
          return ListView(
            padding: withBottomInset(
              context,
              const EdgeInsets.only(bottom: 32),
            ),
            children: [
              controls,
              ?banner,
              onBackground(Column(children: [weekdays, grid()])),
              caption,
            ],
          );
        }
        // 宽屏：换周和星期固定在上方，只滚动课程；行高随窗口伸缩，尽量一屏看完一天。
        return Column(
          children: [
            controls,
            ?banner,
            Expanded(
              child: onBackground(
                Column(
                  children: [
                    weekdays,
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, view) {
                          final inset = MediaQuery.paddingOf(context).bottom;
                          final scale =
                              MediaQuery.textScalerOf(context).scale(10) / 10;
                          final low = 44 * scale.clamp(1.0, 2.0);
                          return SingleChildScrollView(
                            padding: EdgeInsets.only(bottom: inset),
                            child: Column(
                              children: [
                                grid(
                                  rowHeight:
                                      ((view.maxHeight -
                                                  inset -
                                                  _breakHeight * 2 -
                                                  40 * scale) /
                                              _periodCount)
                                          .clamp(low, low > 84 ? low : 84.0),
                                ),
                                caption,
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 宽屏表头：星期与日期同一行，省下的高度留给课程。
class _WideDayLabel extends StatelessWidget {
  final String day;
  final String? date;
  final bool today;
  const _WideDayLabel({
    required this.day,
    required this.date,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: day,
          style: TextStyle(
            fontSize: 14,
            fontWeight: today ? FontWeight.bold : FontWeight.w500,
            color: today ? cs.onPrimary : cs.onSurface,
          ),
          children: [
            if (date != null)
              TextSpan(
                text: '  $date',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: today ? cs.onPrimary : cs.onSurfaceVariant,
                ),
              ),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _DetailRow({
    required this.icon,
    required this.title,
    this.subtitle = '',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _weekCount = 30;
const _periodCount = 12;
const _rowHeight = 62.0;
const _breakHeight = 26.0;
const _periodColWidth = 40.0;
const _widePeriodColWidth = 68.0;

/// 左右滑动换周。外部改周次（箭头、回到本周、导入后定位）时按方向滑过去。
class _WeekPager extends StatefulWidget {
  final int week;
  final ValueChanged<int> onChanged;
  final Widget Function(BuildContext context, int week) builder;
  const _WeekPager({
    required this.week,
    required this.onChanged,
    required this.builder,
  });

  @override
  State<_WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<_WeekPager> {
  late final PageController _pages;
  late int _shown;

  /// 正在执行的程序翻页序号；期间经过的页不算用户换周。
  int _drive = 0;
  bool _driving = false;

  @override
  void initState() {
    super.initState();
    _shown = widget.week;
    _pages = PageController(initialPage: _shown - 1, keepPage: false);
  }

  @override
  void didUpdateWidget(_WeekPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.week == _shown) return;
    _shown = widget.week;
    _driving = true;
    final drive = ++_drive;
    WidgetsBinding.instance.addPostFrameCallback((_) => _slide(drive));
  }

  Future<void> _slide(int drive) async {
    if (!mounted || drive != _drive || !_pages.hasClients) return;
    final target = _shown - 1;
    if (Motion.reduced(context)) {
      _pages.jumpToPage(target);
    } else {
      // 相隔多周时只滑最后一页，不把中间每周都翻一遍。
      final from = _pages.page!;
      if ((target - from).abs() > 1) {
        _pages.jumpToPage(target > from ? target - 1 : target + 1);
      }
      await _pages.animateToPage(
        target,
        duration: Motion.spatialTime,
        curve: Motion.spatialCurve,
      );
    }
    if (!mounted || drive != _drive) return;
    _driving = false;
    // 滑动途中被手指接住时，以手指停下的那一页为准。
    _report(_pages.page!.round() + 1);
  }

  void _report(int week) {
    if (_driving || week == _shown) return;
    _shown = week;
    widget.onChanged(week);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _pages,
    itemCount: _weekCount,
    onPageChanged: (page) => _report(page + 1),
    itemBuilder: (context, page) => widget.builder(context, page + 1),
  );
}

class _ScheduleGridWidget extends StatelessWidget {
  final bool wide;
  final double rowHeight;

  /// 今天所在的（教学周，星期）；未设开学日期时为空。
  final (int, int)? today;
  final int week;
  final ValueChanged<int> onWeekChanged;
  final List<Course> Function(int week) coursesIn;
  final List<Course> Function(int week) otherCoursesIn;
  final List<ExamSlot> Function(int week) examsIn;
  final void Function(ExamSlot slot) onExamClick;
  final int? activePeriod;
  final double courseOpacity;
  final CourseTone Function(String name) toneForCourse;
  final void Function(Course course, bool isThisWeek, int week) onCourseClick;

  const _ScheduleGridWidget({
    required this.wide,
    required this.rowHeight,
    required this.today,
    required this.week,
    required this.onWeekChanged,
    required this.coursesIn,
    required this.otherCoursesIn,
    required this.examsIn,
    required this.onExamClick,
    required this.activePeriod,
    required this.courseOpacity,
    required this.toneForCourse,
    required this.onCourseClick,
  });

  static const double breakHeight = _breakHeight;
  double get periodColWidth => wide ? _widePeriodColWidth : _periodColWidth;

  double _topOf(int period) {
    final breaks = (period > 4 ? 1 : 0) + (period > 8 ? 1 : 0);
    return rowHeight * (period - 1) + breakHeight * breaks;
  }

  @override
  Widget build(BuildContext context) {
    const totalPeriods = _periodCount;
    final totalHeight = _topOf(totalPeriods + 1);
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = (constraints.maxWidth - periodColWidth - 16) / 7;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SizedBox(
            height: totalHeight,
            child: Stack(
              children: [
                // ─── Period Lines ───
                // 宽屏列宽，课与左侧节次离得远，用细线把两边连起来。
                if (wide)
                  for (final p in const [2, 3, 4, 6, 7, 8, 10, 11, 12])
                    Positioned(
                      top: _topOf(p) - .5,
                      left: periodColWidth,
                      right: 0,
                      height: 1,
                      child: ColoredBox(
                        color: cs.outlineVariant.withValues(alpha: .45),
                      ),
                    ),

                // ─── Period Labels & Active Indicator ───
                for (var p = 1; p <= totalPeriods; p++) ...[
                  Positioned(
                    top: _topOf(p),
                    left: 0,
                    width: periodColWidth,
                    height: rowHeight,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p == activePeriod
                            ? cs.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: wide
                            ? _widePeriod(cs, p)
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$p',
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.15,
                                      fontWeight: FontWeight.bold,
                                      color: p == activePeriod
                                          ? cs.onPrimaryContainer
                                          : cs.onSurface,
                                    ),
                                  ),
                                  if (p - 1 < periodTimes.length) ...[
                                    Text(
                                      periodTimes[p - 1][0],
                                      style: TextStyle(
                                        fontSize: 9,
                                        height: 1.15,
                                        color: p == activePeriod
                                            ? cs.onPrimaryContainer
                                            : cs.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      periodTimes[p - 1][1],
                                      style: TextStyle(
                                        fontSize: 9,
                                        height: 1.15,
                                        color: p == activePeriod
                                            ? cs.onPrimaryContainer
                                            : cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ),
                  ),
                ],

                // ─── Break Dividers ───
                Positioned(
                  top: _topOf(5) - breakHeight + 2,
                  left: 0,
                  right: 0,
                  height: breakHeight - 4,
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '午休',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: _topOf(9) - breakHeight + 2,
                  left: 0,
                  right: 0,
                  height: breakHeight - 4,
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '晚休',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),

                // ─── Course Blocks ───
                // 节次列和午休、晚休不动，只有课程随手指左右换周。
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: periodColWidth,
                  right: 0,
                  child: _WeekPager(
                    week: week,
                    onChanged: onWeekChanged,
                    builder: (context, week) =>
                        _buildWeek(context, week, colWidth),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _widePeriod(ColorScheme cs, int p) {
    final active = p == activePeriod;
    final times = p <= periodTimes.length ? periodTimes[p - 1] : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 20,
          child: Text(
            '$p',
            textAlign: TextAlign.center,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: active ? cs.onPrimaryContainer : cs.onSurface,
            ),
          ),
        ),
        if (times != null) ...[
          const SizedBox(width: 6),
          Text(
            '${times[0]}\n${times[1]}',
            style: TextStyle(
              fontSize: 11,
              height: 1.25,
              color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWeek(BuildContext context, int week, double colWidth) {
    final allDisplayed = <(Course, bool)>[
      // 非本周课程在下层。
      for (final c in otherCoursesIn(week)) (c, false),
      for (final c in coursesIn(week)) (c, true),
    ];

    int overlapCountFor(Course target) {
      var count = 0;
      for (final (other, _) in allDisplayed) {
        if (identical(other, target)) continue;
        if (other.day == target.day &&
            other.start < target.start + target.length &&
            target.start < other.start + other.length) {
          count++;
        }
      }
      return count;
    }

    final exams = examsIn(week);
    final cs = Theme.of(context).colorScheme;
    return Stack(
      children: [
        if (wide && today?.$1 == week)
          Positioned(
            top: 0,
            bottom: 0,
            left: colWidth * (today!.$2 - 1),
            width: colWidth,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        for (final (c, thisWeek) in allDisplayed)
          _buildCourseItem(
            context,
            c,
            thisWeek,
            week,
            colWidth,
            overlapCountFor(c),
          ),
        // 考试放在最上层，被盖住的课程在考试详情里列出。
        for (final slot in exams)
          _buildExamItem(
            context,
            slot,
            colWidth,
            allDisplayed
                    .where(
                      (r) =>
                          r.$2 &&
                          slot.overlaps(r.$1.day, r.$1.start, r.$1.length),
                    )
                    .length +
                exams
                    .where(
                      (e) =>
                          !identical(e, slot) &&
                          slot.overlaps(e.day, e.start, e.length),
                    )
                    .length,
          ),
      ],
    );
  }

  /// 课程用浅色块，考试用实色块加「考试」标记；已结束的降为浅底描边。
  Widget _buildExamItem(
    BuildContext context,
    ExamSlot slot,
    double colWidth,
    int overlapCount,
  ) {
    final cs = Theme.of(context).colorScheme;
    final done = slot.exam.finished(DateTime.now());
    final fg = done ? cs.onTertiaryContainer : cs.onTertiary;
    final top = _topOf(slot.start);
    final exam = slot.exam;
    return Positioned(
      top: top,
      left: colWidth * (slot.day - 1),
      width: colWidth,
      height: _topOf(slot.start + slot.length - 1) + rowHeight - top,
      child: Padding(
        padding: const EdgeInsets.all(1.5),
        child: Semantics(
          button: true,
          excludeSemantics: true,
          label:
              '考试，${exam.course}，${slot.time}${exam.room.isEmpty ? '' : '，${exam.room}'}',
          onTap: () => onExamClick(slot),
          child: Material(
            color: done ? cs.tertiaryContainer : cs.tertiary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: done ? BorderSide(color: cs.tertiary) : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onExamClick(slot),
              child: Padding(
                padding: wide
                    ? EdgeInsets.symmetric(
                        horizontal: colWidth >= 120 ? 10 : 7,
                        vertical: slot.length > 1 ? 5 : 2,
                      )
                    : const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                child: wide
                    ? _WideBlockContent(
                        title: exam.course,
                        color: fg,
                        roomy: colWidth >= 120,
                        badge: overlapCount > 0
                            ? '考试 · 重叠+$overlapCount'
                            : '考试',
                        keep: 2,
                        details: [
                          (Icons.schedule_rounded, slot.time),
                          if (exam.room.isNotEmpty)
                            (Icons.place_outlined, exam.room),
                          if (exam.seat.isNotEmpty)
                            (Icons.event_seat_outlined, '座位 ${exam.seat}'),
                          if (exam.name.isNotEmpty)
                            (Icons.assignment_outlined, exam.name),
                        ],
                      )
                    : _CompactExamContent(
                        slot: slot,
                        color: fg,
                        overlapCount: overlapCount,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCourseItem(
    BuildContext context,
    Course course,
    bool isThisWeek,
    int week,
    double colWidth,
    int overlapCount,
  ) {
    if (course.day < 1 || course.day > 7 || course.start < 1) {
      return const SizedBox();
    }

    final top = _topOf(course.start);
    final bottom =
        _topOf(course.start + (course.length > 0 ? course.length : 1) - 1) +
        rowHeight;
    final left = colWidth * (course.day - 1);
    final height = bottom - top;

    final tone = toneForCourse(course.name);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    final baseBg = isThisWeek
        ? (isDark ? tone.dark : tone.light)
        : cs.surfaceContainerLow;
    final bg = baseBg.withValues(alpha: courseOpacity);
    final fg = isThisWeek
        ? (isDark ? tone.onDark : tone.onLight)
        : cs.onSurfaceVariant;

    final times = courseTime(course);

    return Positioned(
      top: top,
      left: left,
      width: colWidth,
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(1.5),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onCourseClick(course, isThisWeek, week),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: wide
                  ? EdgeInsets.symmetric(
                      horizontal: colWidth >= 120 ? 10 : 7,
                      // 单节课的矮格子收紧留白，保证教室放得下。
                      vertical: course.length > 1 ? 6 : 2,
                    )
                  : const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: !isThisWeek
                    ? Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.5),
                      )
                    : null,
              ),
              // 内容按格子高度取舍：先课程名，再教室；上课时间左侧节次列已有，
              // 只在三节以上的高格里补充。行数按系统字号换算后分配，避免溢出格子。
              child: wide
                  ? _WideBlockContent(
                      title: course.name,
                      details: [
                        if (course.room.isNotEmpty)
                          (Icons.place_outlined, course.room),
                        if (times != null)
                          (Icons.schedule_rounded, '${times[0]}–${times[1]}'),
                        if (course.teacher.isNotEmpty)
                          (Icons.person_outline_rounded, course.teacher),
                        if (course.assessment.isNotEmpty)
                          (Icons.assignment_outlined, course.assessment),
                      ],
                      color: fg,
                      roomy: colWidth >= 120,
                      badge: overlapCount > 0
                          ? '重叠+$overlapCount'
                          : isThisWeek
                          ? null
                          : '非本周',
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final scale =
                            MediaQuery.textScalerOf(context).scale(10) / 10;
                        final h = box.maxHeight / scale;
                        final showOtherWeek = !isThisWeek && h >= 70;
                        final showOverlap = overlapCount > 0 && h >= 62;
                        const badgeHeight = 15.5, nameLine = 11 * 1.2;
                        final roomSize = h < 84 ? 9.0 : 10.0;
                        final roomLine = roomSize * 1.15;
                        final gap = 2 / scale + .5;
                        var left =
                            h -
                            (showOtherWeek ? badgeHeight : 0) -
                            (showOverlap ? badgeHeight : 0);
                        // 大字号下的单节课只剩两行：课名、教室各一行。
                        final nameLines = left >= 76
                            ? 3
                            : course.room.isEmpty ||
                                  left >= nameLine * 2 + gap + roomLine
                            ? 2
                            : 1;
                        left -= nameLines * nameLine;
                        final roomLines = course.room.isEmpty
                            ? 0
                            : ((left - gap) / roomLine).floor().clamp(0, 3);
                        if (roomLines > 0) left -= roomLines * roomLine + gap;
                        final showTime =
                            times != null && h >= 150 && left >= 24;
                        if (showTime) left -= 24;
                        final showAssess =
                            course.assessment.isNotEmpty &&
                            h >= 150 &&
                            left >= 15;
                        return ClipRect(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (showOtherWeek)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 2),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '非本周',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: 8,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (showOverlap)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 2),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '重叠+$overlapCount',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: fg,
                                    ),
                                  ),
                                ),
                              Text(
                                course.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.2,
                                  fontWeight: FontWeight.bold,
                                  color: fg,
                                ),
                                maxLines: nameLines,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                              if (roomLines > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '@${course.room}',
                                    style: TextStyle(
                                      fontSize: roomSize,
                                      height: 1.15,
                                      color: fg,
                                    ),
                                    maxLines: roomLines,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              if (showTime)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '${times[0]}\n${times[1]}',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: fg.withValues(alpha: 0.9),
                                      height: 1.1,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              if (showAssess)
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Text(
                                    course.assessment,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: fg,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 宽屏课程块：左对齐、字号更大，格子有余量时依次补上时间、教师和考核方式。
class _WideBlockContent extends StatelessWidget {
  final String title;

  /// 按重要程度排列；前 [keep] 条先于课名换行占位。
  final List<(IconData, String)> details;
  final int keep;
  final Color color;
  final bool roomy;
  final String? badge;
  const _WideBlockContent({
    required this.title,
    required this.details,
    this.keep = 1,
    required this.color,
    required this.roomy,
    required this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final nameStyle = TextStyle(
      fontSize: roomy ? 14 : 12.5,
      height: 1.2,
      fontWeight: FontWeight.bold,
      color: color,
    );
    final detailStyle = TextStyle(
      fontSize: roomy ? 12 : 11,
      height: 1.2,
      color: color,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        // 各留 1dp 给取整误差。
        final nameLine = scaler.scale(nameStyle.fontSize!) * 1.2 + 1;
        final detailLine = scaler.scale(detailStyle.fontSize!) * 1.2 + 1;
        const gap = 3.0;
        // 先保住课名一行、首要信息和角标，再让课名换行，剩下的高度给其余信息。
        var left = box.maxHeight - nameLine;
        bool take() {
          if (left < detailLine + gap) return false;
          left -= detailLine + gap;
          return true;
        }

        var kept = details.isNotEmpty && take() ? 1 : 0;
        final showBadge = badge != null && take();
        while (kept > 0 && kept < keep && kept < details.length && take()) {
          kept++;
        }
        final painter = TextPainter(
          text: TextSpan(
            text: title,
            style: DefaultTextStyle.of(context).style.merge(nameStyle),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 3,
        )..layout(maxWidth: box.maxWidth);
        final wanted = painter.computeLineMetrics().length;
        painter.dispose();
        final extraName = (left / nameLine).floor().clamp(
          0,
          (wanted - 1).clamp(0, 2),
        );
        left -= extraName * nameLine;
        while (kept > 0 && kept < details.length && take()) {
          kept++;
        }

        return ClipRect(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showBadge)
                Container(
                  height: detailLine,
                  margin: const EdgeInsets.only(bottom: gap),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badge!,
                    maxLines: 1,
                    softWrap: false,
                    style: detailStyle.copyWith(
                      fontSize: 10,
                      height: 1.3,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              Text(
                title,
                maxLines: 1 + extraName,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
              for (final (icon, text) in details.take(kept))
                Padding(
                  padding: const EdgeInsets.only(top: gap),
                  child: Row(
                    children: [
                      if (roomy) ...[
                        Icon(icon, size: 13, color: color),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: detailStyle,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 手机上的考试格：列宽只有四十多 dp，考试时间分两行写全，优先于教室。
class _CompactExamContent extends StatelessWidget {
  final ExamSlot slot;
  final Color color;
  final int overlapCount;
  const _CompactExamContent({
    required this.slot,
    required this.color,
    required this.overlapCount,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      final nameLine = scaler.scale(11) * 1.2 + .5;
      final smallLine = scaler.scale(9) * 1.15 + .5;
      final timeLine = scaler.scale(10) * 1.15 + .5;
      final badgeLine = smallLine + 4;
      final room = slot.exam.room;
      // 大字号的单节格放不下两行时间，缩小写全，不截断。
      final timeHeight = (box.maxHeight - nameLine - 2).clamp(
        0.0,
        timeLine * 2,
      );
      var left = box.maxHeight - nameLine - timeHeight - 2;
      final showBadge = left >= badgeLine;
      if (showBadge) left -= badgeLine;
      final roomLines = room.isEmpty || left < smallLine + 2
          ? 0
          : ((left - 2) / smallLine).floor().clamp(1, 2);
      if (roomLines > 0) left -= roomLines * smallLine + 2;
      final extraName = (left / nameLine).floor().clamp(0, 2);
      return ClipRect(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showBadge)
              Container(
                height: badgeLine - 2,
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    overlapCount > 0 ? '考试+$overlapCount' : '考试',
                    style: TextStyle(
                      fontSize: 9,
                      height: 1.15,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ),
            Text(
              slot.exam.course,
              maxLines: 1 + extraName,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: timeHeight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  slot.to == null
                      ? '${slot.from}\n开始'
                      : '${slot.from}\n–${slot.to}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
            if (roomLines > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '@$room',
                  maxLines: roomLines,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9, height: 1.15, color: color),
                ),
              ),
          ],
        ),
      );
    },
  );
}

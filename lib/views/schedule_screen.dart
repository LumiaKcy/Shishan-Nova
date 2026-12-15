import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../theme/motion.dart';
import '../models/models.dart';
import '../services/calendar_export.dart';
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

  int? _weekToLocate(Snapshot? snapshot) {
    if (snapshot == null) return null;
    final start =
        snapshot.startDate ??
        (snapshot.tableSource == 'official'
            ? recommendedTeachingStart(snapshot.term)
            : null);
    return currentWeek(start);
  }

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
          EmptyState(
            icon: Icons.calendar_month_rounded,
            title: '把课表带在身边',
            subtitle: '从学校官方页面导入，或手动添加课程，按周查看课程、教室与节次。',
          ),
        ],
      );
    }

    List<Course> coursesIn(int week) =>
        snapshot.courses.where((c) => c.active(week)).toList();
    List<Course> othersIn(int week) => _showOthers
        ? snapshot.courses.where((c) => !c.active(week)).toList()
        : <Course>[];
    final hasManual = snapshot.courses.any((c) => c.manual);
    final bgPath = widget.controller.scheduleBgPath;
    final hasBgFile =
        bgPath != null && bgPath.isNotEmpty && File(bgPath).existsSync();

    final scheduleBoard = Column(
      children: [
        // ─── Week Days Header ───
        Padding(
          padding: const EdgeInsets.only(left: 48, right: 8, top: 8, bottom: 4),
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
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: isToday
                        ? cs.primary
                        : cs.primary.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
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
                            color: isToday ? cs.onPrimary : cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),

        // ─── Schedule 7-Day Grid ───
        _ScheduleGridWidget(
          week: _selectedWeek,
          onWeekChanged: _selectWeek,
          coursesIn: coursesIn,
          otherCoursesIn: othersIn,
          activePeriod: _activePeriod,
          courseOpacity: widget.controller.courseBlockOpacity,
          toneForCourse: widget.controller.toneForCourse,
          onCourseClick: (course, isThisWeek, week) => _showCourseSheet(
            course,
            isThisWeek,
            coursesIn(week),
            othersIn(week),
          ),
        ),
      ],
    );

    return ListView(
      padding: withBottomInset(context, const EdgeInsets.only(bottom: 32)),
      children: [
        // ─── Week Controls ───
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              IconButton.filledTonal(
                onPressed: _selectedWeek > 1
                    ? () => _selectWeek(_selectedWeek - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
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
              IconButton.filledTonal(
                onPressed: _selectedWeek < _weekCount
                    ? () => _selectWeek(_selectedWeek + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              if (weekToLocate != null && weekToLocate != _selectedWeek)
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
        ),

        // ─── Missing Start Date Banner ───
        if (snapshot.startDate == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
                          '设置开学日期，启用本周定位、日期表头和日历导出',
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
          ),

        if (hasBgFile)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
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
                      color: cs.surface.withValues(alpha: isDark ? 0.68 : 0.62),
                    ),
                  ),
                  scheduleBoard,
                ],
              ),
            ),
          )
        else
          scheduleBoard,

        // ─── Timestamp Caption ───
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            '更新于 ${DateFormat('MM.dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(snapshot.tableAt))} · 节次时间为华农作息参考，以学校通知为准',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ),
      ],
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
  final int week;
  final ValueChanged<int> onWeekChanged;
  final List<Course> Function(int week) coursesIn;
  final List<Course> Function(int week) otherCoursesIn;
  final int? activePeriod;
  final double courseOpacity;
  final CourseTone Function(String name) toneForCourse;
  final void Function(Course course, bool isThisWeek, int week) onCourseClick;

  const _ScheduleGridWidget({
    required this.week,
    required this.onWeekChanged,
    required this.coursesIn,
    required this.otherCoursesIn,
    required this.activePeriod,
    required this.courseOpacity,
    required this.toneForCourse,
    required this.onCourseClick,
  });

  static const double rowHeight = 62.0;
  static const double breakHeight = 26.0;
  static const double periodColWidth = 40.0;

  double _topOf(int period) {
    final breaks = (period > 4 ? 1 : 0) + (period > 8 ? 1 : 0);
    return rowHeight * (period - 1) + breakHeight * breaks;
  }

  @override
  Widget build(BuildContext context) {
    const totalPeriods = 12;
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
                        child: Column(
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

    return Stack(
      children: [
        for (final (c, thisWeek) in allDisplayed)
          _buildCourseItem(
            context,
            c,
            thisWeek,
            week,
            colWidth,
            overlapCountFor(c),
          ),
      ],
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
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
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
              child: LayoutBuilder(
                builder: (context, box) {
                  final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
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
                  final showTime = times != null && h >= 150 && left >= 24;
                  if (showTime) left -= 24;
                  final showAssess =
                      course.assessment.isNotEmpty && h >= 150 && left >= 15;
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

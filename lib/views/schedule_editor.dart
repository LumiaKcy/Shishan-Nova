import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../services/calendar_export.dart';
import '../theme/theme.dart';
import 'adaptive_layout.dart';

class ScheduleMedia {
  static const channel = MethodChannel('dev.shishan.campus/media');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<String?> pickScheduleBackground() async {
    if (!_isAndroid) return null;
    try {
      return await channel.invokeMethod<String>('pickScheduleBackground');
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearScheduleBackground() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod<bool>('clearScheduleBackground');
    } catch (_) {}
  }
}

class _SlotDraft {
  int day;
  int start;
  int end;
  final TextEditingController roomController;
  Set<int> weeks;

  _SlotDraft({
    this.day = 1,
    this.start = 1,
    this.end = 2,
    String room = '',
    Set<int>? weeks,
  }) : roomController = TextEditingController(text: room),
       weeks = weeks ?? Set<int>.from(List<int>.generate(16, (i) => i + 1));

  void dispose() => roomController.dispose();
}

Future<bool> openCourseEditor(
  BuildContext context,
  CampusController controller, {
  Course? existing,
  Course? draft,
  Term? term,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => ScheduleCourseEditorScreen(
        controller: controller,
        existing: existing,
        draft: draft,
        term: term,
      ),
    ),
  );
  return saved == true;
}

class ScheduleCourseEditorScreen extends StatefulWidget {
  final CampusController controller;
  final Course? existing;
  final Course? draft;
  final Term? term;

  const ScheduleCourseEditorScreen({
    super.key,
    required this.controller,
    this.existing,
    this.draft,
    this.term,
  });

  @override
  State<ScheduleCourseEditorScreen> createState() =>
      _ScheduleCourseEditorScreenState();
}

class _ScheduleCourseEditorScreenState
    extends State<ScheduleCourseEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _teacherController;
  late final TextEditingController _assessmentController;
  late final TextEditingController _creditController;
  late final List<_SlotDraft> _slots;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final base = widget.existing ?? widget.draft;
    _nameController = TextEditingController(text: base?.name ?? '');
    _teacherController = TextEditingController(text: base?.teacher ?? '');
    _assessmentController = TextEditingController(text: base?.assessment ?? '');
    _creditController = TextEditingController(
      text: base?.credit != null ? base!.credit!.toString() : '',
    );

    if (base != null) {
      final start = base.start.clamp(1, periodTimes.length);
      final end = (base.start + (base.length > 0 ? base.length : 1) - 1).clamp(
        start,
        periodTimes.length,
      );
      _slots = [
        _SlotDraft(
          day: base.day.clamp(1, 7),
          start: start,
          end: end,
          room: base.room,
          weeks: base.weeks.isNotEmpty
              ? Set<int>.from(base.weeks)
              : Set<int>.from(List<int>.generate(16, (i) => i + 1)),
        ),
      ];
    } else {
      _slots = [_SlotDraft()];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _teacherController.dispose();
    _assessmentController.dispose();
    _creditController.dispose();
    for (final s in _slots) {
      s.dispose();
    }
    super.dispose();
  }

  Future<void> _pickWeeks(_SlotDraft slot) async {
    final selected = Set<int>.from(slot.weeks);
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void applyPreset(Iterable<int> values) {
              setDialogState(() {
                selected
                  ..clear()
                  ..addAll(values);
              });
            }

            return AlertDialog(
              title: const Text('选择上课周次'),
              content: SizedBox(
                width: 320,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            label: const Text('1–16 周'),
                            onPressed: () =>
                                applyPreset(List.generate(16, (i) => i + 1)),
                          ),
                          ActionChip(
                            label: const Text('1–20 周'),
                            onPressed: () =>
                                applyPreset(List.generate(20, (i) => i + 1)),
                          ),
                          ActionChip(
                            label: const Text('单周'),
                            onPressed: () => applyPreset(
                              List.generate(
                                20,
                                (i) => i + 1,
                              ).where((w) => w.isOdd),
                            ),
                          ),
                          ActionChip(
                            label: const Text('双周'),
                            onPressed: () => applyPreset(
                              List.generate(
                                20,
                                (i) => i + 1,
                              ).where((w) => w.isEven),
                            ),
                          ),
                          ActionChip(
                            label: const Text('清空'),
                            onPressed: () => applyPreset(const []),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List.generate(25, (i) {
                          final w = i + 1;
                          final on = selected.contains(w);
                          return FilterChip(
                            label: Text('$w'),
                            selected: on,
                            showCheckmark: false,
                            onSelected: (val) {
                              setDialogState(() {
                                if (val) {
                                  selected.add(w);
                                } else {
                                  selected.remove(w);
                                }
                              });
                            },
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.of(dialogContext).pop(selected),
                  child: Text('确定 (${selected.length} 周)'),
                ),
              ],
            );
          },
        );
      },
    );
    if (result != null && result.isNotEmpty) {
      setState(() => slot.weeks = result);
    }
  }

  List<Course> _buildCourses() {
    final name = _nameController.text.trim();
    final teacher = _teacherController.text.trim();
    final assessment = _assessmentController.text.trim();
    final creditText = _creditController.text.trim();
    final credit = creditText.isEmpty ? null : double.tryParse(creditText);

    return _slots.map((s) {
      final weeks = s.weeks.toList()..sort();
      return Course(
        name: name,
        room: s.roomController.text.trim(),
        teacher: teacher,
        day: s.day,
        start: s.start,
        length: s.end - s.start + 1,
        weeks: weeks,
        assessment: assessment,
        courseCode:
            widget.existing?.courseCode ?? widget.draft?.courseCode ?? '',
        credit: credit,
        manual: widget.existing?.manual ?? true,
      );
    }).toList();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_slots.any((s) => s.weeks.isEmpty)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请为每个时间段至少选择 1 个上课周次')));
      return;
    }

    final built = _buildCourses();
    final existingCourses =
        widget.controller.state.snapshot?.courses ?? const [];
    final conflicts = <Course>[];
    for (final candidate in built) {
      for (final other in existingCourses) {
        if (_isEditing && identical(other, widget.existing)) continue;
        if (_isEditing && other == widget.existing) continue;
        if (candidate.conflictsWith(other)) {
          conflicts.add(other);
        }
      }
    }

    if (conflicts.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('检测到时间冲突'),
          content: Text(
            '与现有课程「${conflicts.map((c) => c.name).toSet().join('、')}」的上课时间或周次有重叠，仍要保存吗？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('返回修改'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('仍然保存'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        await widget.controller.updateCourse(widget.existing!, built.first);
      } else {
        await widget.controller.addManualCourses(built, term: widget.term);
      }
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final days = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '修改课程' : '添加课程'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('保存'),
            ),
          ),
        ],
      ),
      body: ContentWidth(
        maxWidth: 680,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: '课程名称 *',
                  hintText: '例如：植物学',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请填写课程名称' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _teacherController,
                      decoration: const InputDecoration(
                        labelText: '任课教师',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _creditController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '学分',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isEmpty) return null;
                        final parsed = double.tryParse(t);
                        if (parsed == null || !parsed.isFinite || parsed < 0) {
                          return '请输入有效学分';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _assessmentController,
                decoration: const InputDecoration(
                  labelText: '考核形式（可选）',
                  hintText: '例如：考试 / 考查',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '上课时间段',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (!_isEditing)
                    TextButton.icon(
                      onPressed: () => setState(() => _slots.add(_SlotDraft())),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('添加时间段'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _slots.length; i++) ...[
                _buildSlotCard(context, i, _slots[i], days, cs),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlotCard(
    BuildContext context,
    int index,
    _SlotDraft slot,
    List<String> days,
    ColorScheme cs,
  ) {
    final weeksList = slot.weeks.toList()..sort();
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  _slots.length > 1 ? '时间段 ${index + 1}' : '上课安排',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (!_isEditing && _slots.length > 1)
                  IconButton(
                    tooltip: '删除时间段',
                    onPressed: () {
                      setState(() {
                        final removed = _slots.removeAt(index);
                        removed.dispose();
                      });
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                final stacked = constraints.maxWidth < 330 || scale > 1.25;
                const fieldPadding = EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                );

                final dayField = DropdownButtonFormField<int>(
                  initialValue: slot.day,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '星期',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: fieldPadding,
                  ),
                  items: List.generate(
                    7,
                    (d) => DropdownMenuItem(
                      value: d + 1,
                      child: Text(days[d], overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) setState(() => slot.day = v);
                  },
                );

                final startField = DropdownButtonFormField<int>(
                  initialValue: slot.start,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '开始节次',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: fieldPadding,
                  ),
                  items: List.generate(
                    periodTimes.length,
                    (p) => DropdownMenuItem(
                      value: p + 1,
                      child: Text(
                        '第 ${p + 1} 节',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      slot.start = v;
                      if (slot.end < v) slot.end = v;
                    });
                  },
                );

                final endField = DropdownButtonFormField<int>(
                  initialValue: slot.end,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '结束节次',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: fieldPadding,
                  ),
                  items: List.generate(periodTimes.length - slot.start + 1, (
                    offset,
                  ) {
                    final p = slot.start + offset;
                    return DropdownMenuItem(
                      value: p,
                      child: Text('第 $p 节', overflow: TextOverflow.ellipsis),
                    );
                  }),
                  onChanged: (v) {
                    if (v != null) setState(() => slot.end = v);
                  },
                );

                if (stacked) {
                  return Column(
                    children: [
                      dayField,
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: startField),
                          const SizedBox(width: 8),
                          Expanded(child: endField),
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: dayField),
                    const SizedBox(width: 8),
                    Expanded(child: startField),
                    const SizedBox(width: 8),
                    Expanded(child: endField),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: slot.roomController,
              decoration: const InputDecoration(
                labelText: '上课教室（可选）',
                hintText: '例如：三教 B203',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _pickWeeks(slot),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(Icons.date_range_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        weeksList.isEmpty
                            ? '请选择上课周次'
                            : '第 ${weeksList.join('、')} 周（共 ${weeksList.length} 周）',
                        style: TextStyle(fontSize: 13, color: cs.onSurface),
                      ),
                    ),
                    Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showCourseColorPicker(
  BuildContext context,
  CampusController controller,
  String courseName,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final currentKey = normalizedCourseName(courseName);
  final currentOverride =
      controller.courseColorOverrides[currentKey] ??
      controller.courseColorOverrides[courseName.trim()];

  await showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '课程配色 · $courseName',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (currentOverride != null)
                    TextButton(
                      onPressed: () async {
                        await controller.setCourseColor(courseName, null);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                      child: const Text('恢复自动'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: List.generate(courseTones.length, (index) {
                  final tone = courseTones[index];
                  final bg = isDark ? tone.dark : tone.light;
                  final fg = isDark ? tone.onDark : tone.onLight;
                  final active = currentOverride == index;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await controller.setCourseColor(courseName, index);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    child: Container(
                      width: 72,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(14),
                        border: active
                            ? Border.all(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            active
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            size: 18,
                            color: fg,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            courseToneNames[index],
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showScheduleAppearanceSheet(
  BuildContext context,
  CampusController controller,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final hasBg =
              controller.scheduleBgPath != null &&
              controller.scheduleBgPath!.isNotEmpty;
          final pct = (controller.courseBlockOpacity * 100).round();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '课表外观与背景',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '使用系统图片选择器挑选课表背景，无需额外存储权限；背景图会自动叠加浅/深色遮罩以保证节次和文字可读。',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            final picked =
                                await ScheduleMedia.pickScheduleBackground();
                            if (picked != null && picked.isNotEmpty) {
                              await controller.setScheduleBackground(picked);
                            } else if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    '未选择背景图片（仅支持在 Android 设备从系统相册选取）',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(hasBg ? '更换背景图' : '选择背景图'),
                        ),
                      ),
                      if (hasBg) ...[
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await controller.setScheduleBackground(null);
                            await ScheduleMedia.clearScheduleBackground();
                          },
                          icon: const Icon(Icons.hide_image_outlined),
                          label: const Text('移除'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '课程格子不透明度',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text('$pct%'),
                    ],
                  ),
                  Slider(
                    value: controller.courseBlockOpacity,
                    min: 0.45,
                    max: 1.0,
                    divisions: 11,
                    label: '$pct%',
                    onChanged: (v) => controller.setCourseBlockOpacity(v),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

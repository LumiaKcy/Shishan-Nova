import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/campus_controller.dart';
import 'calendar_export.dart';

const alerts = MethodChannel('dev.shishan.campus/alerts');

/// 一类提醒的开关、提前时间及可选范围（分钟）。
enum AlertKind {
  course('courseAlerts', 'courseLead', '课程提醒', 15, 180, [
    5,
    10,
    15,
    20,
    30,
    60,
  ]),
  exam('examAlerts', 'examLead', '考试提醒', 60, 10080, [
    30,
    60,
    90,
    120,
    1440,
    2880,
  ]);

  final String key, leadKey, title;
  final int defaultLead, maxLead;
  final List<int> presets;
  const AlertKind(
    this.key,
    this.leadKey,
    this.title,
    this.defaultLead,
    this.maxLead,
    this.presets,
  );

  bool enabled(SharedPreferences p) => p.getBool(key) ?? false;
  int lead(SharedPreferences p) =>
      (p.getInt(leadKey) ?? defaultLead).clamp(1, maxLead);
}

String leadLabel(int minutes) {
  final days = minutes ~/ 1440, hours = minutes % 1440 ~/ 60;
  final rest = minutes % 60;
  return [
    if (days > 0) '$days 天',
    if (hours > 0) '$hours 小时',
    if (rest > 0) '$rest 分钟',
  ].join(' ');
}

int _generation = 0;
Future<void> syncAlerts(CampusController c) async {
  if (c.state.restoring) return;
  final id = ++_generation;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (id != _generation) return;
    final entries = <String, Map>{};
    void add(DateTime start, int lead, String title, String room) {
      final at = start.subtract(Duration(minutes: lead)).millisecondsSinceEpoch;
      if (at <= DateTime.now().millisecondsSinceEpoch) return;
      entries['$at$title$room'] = {
        'at': at,
        // 晚到也只在开始前补发。
        'until': start.millisecondsSinceEpoch,
        'title': title,
        'body': '${start.toString().substring(5, 16)}  $room',
      };
    }

    final s = c.state.snapshot;
    final date = s?.startDate;
    if (!c.state.demo && date != null && AlertKind.course.enabled(prefs)) {
      final lead = AlertKind.course.lead(prefs);
      for (final course in s!.courses) {
        final time = courseTime(course)?.first.split(':');
        if (time == null || course.day < 1 || course.day > 7) continue;
        for (final w in course.weeks.isEmpty ? defaultWeeks : course.weeks) {
          if (w < 1 || w > 53) continue;
          add(
            DateTime(
              date.year,
              date.month,
              date.day + 7 * (w - 1) + course.day - 1,
              int.parse(time.first),
              int.parse(time.last),
            ),
            lead,
            '上课 · ${course.name}',
            course.room,
          );
        }
      }
    }
    if (!c.state.demo && AlertKind.exam.enabled(prefs)) {
      final lead = AlertKind.exam.lead(prefs);
      for (final exam in c.examResult?.exams ?? []) {
        if (exam.start != null) {
          add(exam.start!, lead, '考试 · ${exam.course}', exam.room);
        }
      }
    }
    final list = entries.values.toList()
      ..sort((a, b) => (a['at'] as int).compareTo(b['at']));
    await alerts.invokeMethod('schedule', jsonEncode(list));
  } on MissingPluginException {
    return;
  } on PlatformException {
    return;
  }
}

class ReminderPage extends StatefulWidget {
  final CampusController controller;
  const ReminderPage(this.controller, {super.key});
  @override
  State<ReminderPage> createState() => _ReminderPage();
}

class _ReminderPage extends State<ReminderPage> {
  late final prefs = SharedPreferences.getInstance();
  late final AppLifecycleListener _lifecycle;
  Map<String, bool>? _status;

  @override
  void initState() {
    super.initState();
    // 从系统设置返回后更新状态。
    _lifecycle = AppLifecycleListener(onResume: _readStatus);
    _readStatus();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _readStatus() async {
    try {
      final s = await alerts.invokeMapMethod<String, bool>('status');
      if (mounted) setState(() => _status = s);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _enable() async {
    if (await alerts.invokeMethod<bool>('enable') == true) return true;
    _say('请在系统设置中允许通知');
    return false;
  }

  Future<void> _pickLead(SharedPreferences p, AlertKind kind) async {
    final value = await showDialog<int>(
      context: context,
      builder: (_) => LeadTimeDialog(kind: kind, current: kind.lead(p)),
    );
    if (value == null) return;
    await p.setInt(kind.leadKey, value);
    await syncAlerts(widget.controller);
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    if (!await _enable()) return;
    await alerts.invokeMethod('test');
    _say('1 分钟后发送测试提醒，可以先锁屏等待');
  }

  Future<void> _openSettings() async {
    final opened = await const MethodChannel(
      'dev.shishan.campus/schedule_widget',
    ).invokeMethod<bool>('openSettings');
    if (opened != true) _say('无法打开系统设置，请手动进入应用信息页');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('学习提醒')),
    body: FutureBuilder(
      future: prefs,
      builder: (context, s) {
        final p = s.data;
        if (p == null) return const Center(child: CircularProgressIndicator());
        final status = _status;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final kind in AlertKind.values) ...[
              SwitchListTile(
                title: Text(kind.title),
                subtitle: Text(
                  kind == AlertKind.course ? '需导入课表并设置开学日期' : '按最近一次同步的考试列表安排',
                ),
                value: kind.enabled(p),
                onChanged: (v) async {
                  if (v && !await _enable()) return;
                  await p.setBool(kind.key, v);
                  await syncAlerts(widget.controller);
                  if (mounted) setState(() {});
                },
              ),
              ListTile(
                enabled: kind.enabled(p),
                leading: const Icon(Icons.more_time_rounded),
                title: const Text('提醒时间'),
                subtitle: Text(
                  '${kind == AlertKind.course ? '上课' : '考试'}前 ${leadLabel(kind.lead(p))}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickLead(p, kind),
              ),
            ],
            const Divider(height: 32),
            if (status != null) ...[
              ListTile(
                leading: Icon(
                  status['exact'] == true
                      ? Icons.alarm_on_rounded
                      : Icons.alarm_off_rounded,
                ),
                title: Text(status['exact'] == true ? '准点提醒已启用' : '准点提醒未启用'),
                subtitle: status['exact'] == true
                    ? null
                    : const Text('请在系统设置中允许“闹钟和提醒”，否则提醒可能推迟'),
              ),
              ListTile(
                leading: const Icon(Icons.battery_saver_rounded),
                title: Text(
                  status['unrestricted'] == true ? '后台不受省电限制' : '后台可能受省电限制',
                ),
                subtitle: const Text('小米、OPPO、vivo、华为等手机，请允许自启动，并把省电策略设为无限制'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _openSettings,
              ),
            ],
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('测试提醒'),
              subtitle: const Text('1 分钟后发送，并显示实际晚了多久'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _test,
            ),
            const SizedBox(height: 16),
            const Text(
              '强行停止应用后，需重新打开一次才会恢复提醒。',
            ),
          ],
        );
      },
    ),
  );
}

/// 选常用的提前时间，或直接输入分钟数。
class LeadTimeDialog extends StatefulWidget {
  final AlertKind kind;
  final int current;
  const LeadTimeDialog({super.key, required this.kind, required this.current});
  @override
  State<LeadTimeDialog> createState() => _LeadTimeDialogState();
}

class _LeadTimeDialogState extends State<LeadTimeDialog> {
  late final _text = TextEditingController(text: '${widget.current}');

  int? get _value {
    final n = int.tryParse(_text.text);
    return n != null && n >= 1 && n <= widget.kind.maxLead ? n : null;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    return AlertDialog(
      scrollable: true,
      title: Text('${widget.kind.title}时间'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final n in widget.kind.presets)
                ChoiceChip(
                  label: Text(leadLabel(n)),
                  selected: value == n,
                  onSelected: (_) => setState(() => _text.text = '$n'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            decoration: InputDecoration(
              labelText: '自定义',
              prefixText: '提前 ',
              suffixText: '分钟',
              helperText: value == null ? null : '即提前 ${leadLabel(value)}',
              errorText: value == null
                  ? '请输入 1–${widget.kind.maxLead} 之间的分钟数'
                  : null,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_value != null) Navigator.of(context).pop(_value);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: value == null
              ? null
              : () => Navigator.of(context).pop(value),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/campus_controller.dart';
import 'calendar_export.dart';

const alerts = MethodChannel('dev.shishan.campus/alerts');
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
        'title': title,
        'body': '${start.toString().substring(5, 16)}  $room',
      };
    }

    final s = c.state.snapshot;
    final date = s?.startDate;
    if (!c.state.demo &&
        date != null &&
        prefs.getBool('courseAlerts') == true) {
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
            15,
            '上课 · ${course.name}',
            course.room,
          );
        }
      }
    }
    if (!c.state.demo && prefs.getBool('examAlerts') == true) {
      for (final exam in c.examResult?.exams ?? []) {
        if (exam.start != null) {
          add(exam.start!, 60, '考试 · ${exam.course}', exam.room);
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
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('学习提醒')),
    body: FutureBuilder(
      future: prefs,
      builder: (context, s) {
        final p = s.data;
        if (p == null) return const Center(child: CircularProgressIndicator());
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final (key, title, desc) in [
              ('courseAlerts', '上课前 15 分钟', '需导入课表并设置开学日期'),
              ('examAlerts', '考试前 1 小时', '按最近一次同步的考试列表安排'),
            ])
              SwitchListTile(
                title: Text(title),
                subtitle: Text(desc),
                value: p.getBool(key) ?? false,
                onChanged: (v) async {
                  if (v && await alerts.invokeMethod<bool>('enable') != true) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('请在系统设置中允许通知')),
                      );
                    }
                    return;
                  }
                  await p.setBool(key, v);
                  await syncAlerts(widget.controller);
                  if (mounted) setState(() {});
                },
              ),
            const Text('仅提醒有明确时间的安排。演示模式不发送通知。系统省电策略可能导致延迟，请提前核对考试时间。'),
          ],
        );
      },
    ),
  );
}

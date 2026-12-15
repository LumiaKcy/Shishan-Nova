import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

const List<int> defaultWeeks = [
  1,
  2,
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
  17,
  18,
  19,
  20,
];

const List<List<String>> periodTimes = [
  ['08:00', '08:45'],
  ['08:55', '09:40'],
  ['10:00', '10:45'],
  ['10:55', '11:40'],
  ['14:30', '15:15'],
  ['15:25', '16:10'],
  ['16:30', '17:15'],
  ['17:25', '18:10'],
  ['19:00', '19:45'],
  ['19:50', '20:35'],
  ['20:40', '21:25'],
  ['21:30', '22:15'],
];

List<String>? courseTime(Course course) {
  if (course.start < 1 || course.start > periodTimes.length) return null;
  final from = periodTimes[course.start - 1][0];
  final endIdx = course.start + (course.length > 0 ? course.length : 1) - 2;
  if (endIdx < 0 || endIdx >= periodTimes.length) return null;
  final to = periodTimes[endIdx][1];
  return [from, to];
}

int? currentPeriod([DateTime? time]) {
  final now = time ?? DateTime.now();
  final nowMinutes = now.hour * 60 + now.minute;

  for (var i = 0; i < periodTimes.length; i++) {
    final startParts = periodTimes[i][0].split(':').map(int.parse).toList();
    final endParts = periodTimes[i][1].split(':').map(int.parse).toList();
    final startMin = startParts[0] * 60 + startParts[1];
    final endMin = endParts[0] * 60 + endParts[1];

    if (nowMinutes >= startMin && nowMinutes < endMin) {
      return i + 1;
    }
  }
  return null;
}

class IcsResult {
  final String text;
  final int events;
  final int courses;

  const IcsResult({
    required this.text,
    required this.events,
    required this.courses,
  });
}

String icsEscape(String value) {
  return value
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n');
}

String icsFold(String line) {
  final out = StringBuffer();
  var used = 0;
  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (used + size > 75) {
      out.write('\r\n ');
      used = 1;
    }
    out.write(char);
    used += size;
  }
  return out.toString();
}

IcsResult buildIcs({
  required List<Course> courses,
  required DateTime startDate,
  required String termLabel,
  int reminderMinutes = 15,
  DateTime? now,
}) {
  final current = now ?? DateTime.now().toUtc();
  final stamp = DateFormat("yyyyMMdd'T'HHmmss'Z'").format(current);
  final localFmt = DateFormat("yyyyMMdd'T'HHmmss");

  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Shishan Campus//Timetable//ZH',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:${icsEscape("狮山课表 $termLabel")}',
    'X-WR-TIMEZONE:Asia/Shanghai',
    'BEGIN:VTIMEZONE',
    'TZID:Asia/Shanghai',
    'BEGIN:STANDARD',
    'DTSTART:19700101T000000',
    'TZOFFSETFROM:+0800',
    'TZOFFSETTO:+0800',
    'TZNAME:CST',
    'END:STANDARD',
    'END:VTIMEZONE',
  ];

  var events = 0;
  final usedUids = <String>{};

  for (final course in courses) {
    final times = courseTime(course);
    if (times == null || course.day < 1 || course.day > 7) continue;

    final fromParts = times[0].split(':').map(int.parse).toList();
    final toParts = times[1].split(':').map(int.parse).toList();

    final weeks =
        (course.weeks.isEmpty ? defaultWeeks : course.weeks).toSet().toList()
          ..sort();
    final validWeeks = weeks.where((w) => w >= 1).toList();

    for (final week in validWeeks) {
      final date = DateTime(
        startDate.year,
        startDate.month,
        startDate.day,
      ).add(Duration(days: (week - 1) * 7 + (course.day - 1)));

      final uidHash = (course.name + course.room).hashCode.toRadixString(16);
      final uid =
          '${DateFormat("yyyy-MM-dd").format(date)}-${course.start}-$uidHash@shishan.campus';

      if (!usedUids.add(uid)) continue;

      final dtStart = DateTime(
        date.year,
        date.month,
        date.day,
        fromParts[0],
        fromParts[1],
      );
      final dtEnd = DateTime(
        date.year,
        date.month,
        date.day,
        toParts[0],
        toParts[1],
      );

      lines.add('BEGIN:VEVENT');
      lines.add('UID:$uid');
      lines.add('DTSTAMP:$stamp');
      lines.add('DTSTART;TZID=Asia/Shanghai:${localFmt.format(dtStart)}');
      lines.add('DTEND;TZID=Asia/Shanghai:${localFmt.format(dtEnd)}');
      lines.add('SUMMARY:${icsEscape(course.name)}');
      if (course.room.trim().isNotEmpty) {
        lines.add('LOCATION:${icsEscape(course.room.trim())}');
      }

      final descParts = [
        '第 $week 周 · ${course.periods}',
        if (course.teacher.trim().isNotEmpty) '教师：${course.teacher.trim()}',
      ];
      lines.add('DESCRIPTION:${icsEscape(descParts.join('\n'))}');

      if (reminderMinutes > 0) {
        lines.add('BEGIN:VALARM');
        lines.add('ACTION:DISPLAY');
        lines.add('DESCRIPTION:${icsEscape(course.name)}');
        lines.add('TRIGGER:-PT${reminderMinutes}M');
        lines.add('END:VALARM');
      }
      lines.add('END:VEVENT');
      events++;
    }
  }

  lines.add('END:VCALENDAR');
  final foldedText = '${lines.map(icsFold).join('\r\n')}\r\n';
  final validCourseCount = courses
      .where((c) => courseTime(c) != null && c.day >= 1 && c.day <= 7)
      .length;

  return IcsResult(text: foldedText, events: events, courses: validCourseCount);
}

Future<void> shareIcsFile(
  String text,
  String filename, {
  String subject = '导出课表到日历',
}) async {
  final tempDir = await getTemporaryDirectory();
  final exportDir = Directory('${tempDir.path}/exports');
  if (!await exportDir.exists()) {
    await exportDir.create(recursive: true);
  }
  final file = File('${exportDir.path}/$filename');
  await file.writeAsString(text, encoding: utf8);

  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'text/calendar')],
      subject: subject,
    ),
  );
}

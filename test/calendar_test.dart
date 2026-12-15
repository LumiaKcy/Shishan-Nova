import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/calendar_export.dart';

void main() {
  group('Calendar export tests', () {
    test('courseTime resolves periods correctly', () {
      const course = Course(name: '物理实验', day: 1, start: 1, length: 2);
      final times = courseTime(course);
      expect(times, isNotNull);
      expect(times![0], equals('08:00'));
      expect(times[1], equals('09:40'));
    });

    test('currentPeriod checks time boundaries', () {
      final morning = DateTime(2024, 9, 2, 8, 15);
      expect(currentPeriod(morning), equals(1));

      final evening = DateTime(2024, 9, 2, 21, 40);
      expect(currentPeriod(evening), equals(12));

      final midnight = DateTime(2024, 9, 2, 23, 30);
      expect(currentPeriod(midnight), isNull);
    });

    test('icsFold folds lines to at most 75 octets', () {
      final text = '这是一个非常长的课程描述文本，用于验证 RFC 5545 规范中的 75 字节自动折行规则。' * 3;
      final longLine = 'DESCRIPTION:$text';
      final folded = icsFold(longLine);
      for (final line in folded.split('\r\n')) {
        expect(utf8.encode(line).length <= 75, isTrue);
      }
    });

    test('buildIcs produces full RFC 5545 calendar', () {
      final startDate = DateTime(2024, 9, 2);
      final courses = [
        const Course(
          name: '遗传学',
          room: '二教 101',
          teacher: '赵老师',
          day: 1,
          start: 3,
          length: 2,
          weeks: [1, 2, 3],
        ),
      ];

      final result = buildIcs(
        courses: courses,
        startDate: startDate,
        termLabel: '2024–2025 · 第 1 学期',
      );

      expect(result.events, equals(3));
      expect(result.courses, equals(1));
      expect(result.text.contains('BEGIN:VCALENDAR'), isTrue);
      expect(result.text.contains('SUMMARY:遗传学'), isTrue);
      expect(result.text.contains('LOCATION:二教 101'), isTrue);
      expect(result.text.contains('END:VCALENDAR'), isTrue);
    });
  });
}

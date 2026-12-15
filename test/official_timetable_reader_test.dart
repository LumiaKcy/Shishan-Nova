import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/official_timetable.dart';
import 'package:shishan_campus/services/official_timetable_reader.dart';

Map<String, dynamic> domPayload() => {
  'studentId': '20260001',
  'year': 2026,
  'semester': 1,
  'blocks': <Map<String, dynamic>>[
    {
      'name': '示例课程☆',
      'day': 2,
      'timeline': '(9-11节)5-7周(单),8-11周,13-16周',
      'room': '本部 教室A',
      'teacher': '示例教师',
      'assessment': '考查',
      'credit': '2.0',
    },
    {
      'name': '示例课程☆',
      'day': 2,
      'timeline': '(12-12节)7周,10周',
      'room': '本部 教室A',
      'teacher': '示例教师',
      'assessment': '考查',
      'credit': '2.0',
    },
  ],
  'other': ['实践课程◇示例教师(共18周)/2-19周/无;在线课程☆示例教师(共8周)/2-5周,7-10周/在线修读;'],
};
void main() {
  const term = Term(2026, 1);
  test(
    'real DOM schema supports disjoint weeks, odd weeks and single periods',
    () {
      final raw = OfficialTimetableReader.normalize(
        domPayload(),
        term,
        '20260001',
      );
      final r = OfficialTimetable.parse(raw, term, '20260001');
      expect(r.courses.first.weeks, [5, 7, 8, 9, 10, 11, 13, 14, 15, 16]);
      expect(r.courses.first.name, '示例课程');
      expect(r.courses.first.assessment, '考查');
      expect(r.courses.first.credit, 2);
      expect(r.courses.last.start, 12);
      expect(r.courses.last.length, 1);
      expect(r.courses.last.weeks, [7, 10]);
      expect(r.unscheduled.length, 2);
      expect(r.unscheduled.first.name, '实践课程');
      expect(r.unscheduled.first.teacher, '示例教师');
      expect(r.unscheduled.first.credit, isNull);
      expect(r.unscheduled.first.assessment, isEmpty);
    },
  );
  test(
    'malformed weeks or missing times cannot silently become all-week classes',
    () {
      for (final timeline in [
        '(1-2节)未知',
        '(1-2节)1-3周,部分周',
        '(1-2节)0-18周',
        '(1-2节)20-1周',
        '(1-2节)1-99周',
        '1-2节',
      ]) {
        final raw = domPayload();
        raw['blocks'][0]['timeline'] = timeline;
        expect(
          () => OfficialTimetableReader.normalize(raw, term, null),
          throwsA(isA<ApiException>()),
        );
      }
    },
  );
  test('identity, term, partial and closed timetable preserve old data', () {
    expect(
      () => OfficialTimetableReader.normalize(domPayload(), term, '20260002'),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => OfficialTimetableReader.normalize(
        domPayload(),
        const Term(2026, 2),
        null,
      ),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => OfficialTimetableReader.normalize({'error': '尚未开放'}, term, null),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => OfficialTimetableReader.normalize(
        {...domPayload(), 'blocks': [], 'other': []},
        term,
        null,
      ),
      throwsA(isA<ApiException>()),
    );
    final raw = domPayload();
    raw['blocks'][0]['credit'] = 'NaN';
    expect(
      () => OfficialTimetableReader.normalize(raw, term, null),
      throwsA(isA<ApiException>()),
    );
  });
  test('even weeks, absent credit and exact duplicate arrangements', () {
    final raw = domPayload();
    raw['blocks'][0]['timeline'] = '(1-2节)1-8周(双)';
    raw['blocks'][0]['credit'] = '';
    raw['blocks'].add(Map<String, dynamic>.from(raw['blocks'][0] as Map));
    final r = OfficialTimetable.parse(
      OfficialTimetableReader.normalize(raw, term, null),
      term,
      null,
    );
    expect(r.courses.length, 2);
    expect(r.courses.first.weeks, [2, 4, 6, 8]);
    expect(r.courses.first.credit, isNull);
  });
}

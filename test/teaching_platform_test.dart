import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/teaching_platform.dart';

void main() {
  const term = Term(2026, 1);
  Snapshot snap() => Snapshot(
    term: term,
    tableAt: 1,
    courses: const [
      Course(
        name: '管理学',
        teacher: '教师甲',
        day: 1,
        start: 5,
        length: 2,
        courseCode: 'MG101',
      ),
      Course(name: '统计学', teacher: '教师乙', day: 3, start: 7, length: 2),
      Course(name: '学术英语（人文社科类）', teacher: '王', day: 2, start: 1, length: 2),
      Course(name: '体育', teacher: '甲', day: 4, start: 3, length: 2),
    ],
  );

  Map<String, dynamic> root(
    List<Map<String, dynamic>> courses, {
    int year = 2026,
    int semester = 1,
  }) => {'year': year, 'semester': semester, 'courses': courses};

  test('parse rejects a different term and platform errors', () {
    expect(
      () => TeachingPlatform.parse(
        root([
          {'name': 'a'},
        ], semester: 2),
        term,
      ),
      throwsA(isA<PlatformException>()),
    );
    expect(
      () => TeachingPlatform.parse({'error': '读取失败'}, term),
      throwsA(isA<PlatformException>()),
    );
    expect(
      () => TeachingPlatform.parse(root([]), term),
      throwsA(isA<PlatformException>()),
    );
  });

  test(
    'merge fills assessment and credit by code, then by normalized name',
    () {
      final records = TeachingPlatform.parse(
        root([
          {
            'name': '管理学',
            'courseCode': 'MG101',
            'assessment': '考试',
            'credit': 3,
          },
          {
            'name': '统计学',
            'teacher': '教师乙',
            'assessment': '考查',
            'credit': '2.5',
          },
          {'name': '学术英语(人文社科类)', 'assessment': '考试'},
        ]),
        term,
      );
      final r = TeachingPlatform.merge(snap(), records);
      final byName = {for (final c in r.snapshot.courses) c.name: c};
      expect(byName['管理学']!.assessment, '考试');
      expect(byName['管理学']!.credit, 3);
      expect(byName['统计学']!.assessment, '考查');
      expect(byName['统计学']!.credit, 2.5);
      expect(byName['学术英语（人文社科类）']!.assessment, '考试');
      expect(byName['体育']!.assessment, '');
      expect(r.withoutAssessment, 1);
      expect(r.snapshot.courseMetadata.length, 3);
    },
  );

  test('conflicting records are left blank instead of guessed', () {
    final records = TeachingPlatform.parse(
      root([
        {'name': '体育', 'teacher': '乙', 'assessment': '考试'},
        {'name': '体育', 'teacher': '丙', 'assessment': '考查'},
      ]),
      term,
    );
    final r = TeachingPlatform.merge(snap(), records);
    expect(r.snapshot.courses.firstWhere((c) => c.name == '体育').assessment, '');
  });

  test('teacher disambiguates same-name courses', () {
    final records = TeachingPlatform.parse(
      root([
        {'name': '体育', 'teacher': '甲', 'assessment': '考查'},
        {'name': '体育', 'teacher': '乙', 'assessment': '考试'},
      ]),
      term,
    );
    final r = TeachingPlatform.merge(snap(), records);
    expect(
      r.snapshot.courses.firstWhere((c) => c.name == '体育').assessment,
      '考查',
    );
  });

  test('unscheduled platform courses are added once', () {
    final records = TeachingPlatform.parse(
      root([
        {
          'name': '',
          'details': '劳动教育◇第1-16周',
          'assessment': '考查',
          'unscheduled': true,
        },
      ]),
      term,
    );
    final r = TeachingPlatform.merge(snap(), records);
    expect(r.added, 1);
    expect(r.snapshot.unscheduledCourses.single.name, '劳动教育');
    expect(TeachingPlatform.merge(r.snapshot, records).added, 0);
  });
}

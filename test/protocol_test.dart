import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';

void main() {
  group('Term tests', () {
    test('Term label format', () {
      const term = Term(2024, 1);
      expect(term.label, equals('2024–2025 · 第 1 学期'));
    });

    test('Term current calculation', () {
      final aug = DateTime(2024, 8, 15);
      expect(Term.current(aug), equals(const Term(2024, 1)));

      final mar = DateTime(2025, 3, 1);
      expect(Term.current(mar), equals(const Term(2024, 2)));
    });
  });

  group('Week parser tests', () {
    test('Parses ranges and singles', () {
      expect(
        parseWeeks('1-8周, 10周, 12-16周'),
        equals([1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 13, 14, 15, 16]),
      );
    });

    test('Parses odd / even weeks', () {
      expect(parseWeeks('1-7单周'), equals([1, 3, 5, 7]));
      expect(parseWeeks('2-8双周'), equals([2, 4, 6, 8]));
    });

    test('currentWeek calculation', () {
      final monday = DateTime(2024, 9, 2);
      expect(currentWeek(monday, DateTime(2024, 9, 2)), equals(1));
      expect(currentWeek(monday, DateTime(2024, 9, 8)), equals(1));
      expect(currentWeek(monday, DateTime(2024, 9, 9)), equals(2));
    });
  });

  group('GPA tests', () {
    test('weightedGpa computes weighted average by credits', () {
      final scores = [
        const Score(name: '课程A', value: '90', credit: 4.0, gpa: 4.0),
        const Score(name: '课程B', value: '80', credit: 2.0, gpa: 3.0),
      ];
      // (4 * 4.0 + 2 * 3.0) / 6 = 22 / 6 = 3.6666...
      final gpa = weightedGpa(scores);
      expect(gpa, isNotNull);
      expect((gpa! - 3.6666667).abs() < 0.001, isTrue);
    });

    test('weightedGpa ignores missing or invalid credit/gpa', () {
      final scores = [
        const Score(name: '课程A', value: '通过', credit: null, gpa: null),
        const Score(name: '课程B', value: '80', credit: 2.0, gpa: 3.0),
      ];
      expect(weightedGpa(scores), equals(3.0));
    });
  });

  group('Protocol parsing tests', () {
    test('Parses timetable JSON', () {
      final json = {
        'timetableModels': [
          {
            'name': '作物学实验',
            'room': '农科大楼 302',
            'teacher': '李教授',
            'day': 2,
            'start': 3,
            'step': 2,
            'weekList': [1, 2, 3, 4],
            'khfsmc': '考查',
            'kch': 'AGRI101',
            'xf': '2.0',
          },
        ],
      };

      final courses = Protocol.courses(json);
      expect(courses.length, equals(1));
      final c = courses[0];
      expect(c.name, equals('作物学实验'));
      expect(c.room, equals('农科大楼 302'));
      expect(c.teacher, equals('李教授'));
      expect(c.day, equals(2));
      expect(c.start, equals(3));
      expect(c.length, equals(2));
      expect(c.weeks, equals([1, 2, 3, 4]));
      expect(c.assessment, equals('考查'));
      expect(c.courseCode, equals('AGRI101'));
      expect(c.credit, equals(2.0));
      expect(c.periods, equals('第 3–4 节'));
    });

    test('Parses unscheduled courses', () {
      final json = {
        'others': [
          {'name': '毕业论文', 'teacher': '导师组', 'assessment': '答辩', 'xf': '4.0'},
        ],
        'timetableModels': [
          {'name': '平时训练', 'day': 0, 'start': 0, 'step': 0, 'teacher': '教练'},
        ],
      };

      final others = Protocol.unscheduledCourses(json);
      expect(others.length, equals(2));
      expect(others.any((u) => u.name == '毕业论文' && u.credit == 4.0), isTrue);
      expect(others.any((u) => u.name == '平时训练' && u.teacher == '教练'), isTrue);
    });

    test('Parses scores JSON', () {
      final rows = [
        {
          'kcmc': '高等数学 A',
          'cj': '95',
          'xf': '5.0',
          'jd': '4.5',
          'kcxzmc': '通识必修',
        },
        {'kcmc': '大学英语', 'cj': '88', 'xf': '3.0', 'jd': '3.8', 'kcxzmc': '必修'},
      ];

      final scores = Protocol.scores(rows);
      expect(scores.length, equals(2));
      expect(scores[0].name, equals('高等数学 A'));
      expect(scores[0].value, equals('95'));
      expect(scores[0].credit, equals(5.0));
      expect(scores[0].gpa, equals(4.5));
    });
  });
}

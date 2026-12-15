import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/app_info.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/exams.dart';

import 'package:shishan_campus/services/official_academic_reader.dart';
import 'package:shishan_campus/services/secure_storage.dart';

const term = Term(2026, 1);
const owner = '20260001';
Map<String, dynamic> examPayload({String rowOwner = owner}) => {
  ...term.toJson(),
  'studentId': owner,
  'complete': true,
  'rows': [
    {
      'xh': rowOwner,
      'xnmc': '2026-2027',
      'xqmmc': '1',
      'kcmc': '示例考试',
      'ksmc': '期末考试',
      'kssj': '2026-12-08 09:00-11:00',
      'cdmc': '二教 A101',
    },
  ],
};
Future<void> ready(CampusController c) async {
  for (var i = 0; i < 100 && c.state.restoring; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(c.state.restoring, false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('version labels match pubspec', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('version: $appVersion+$appBuild\n'),
    );
  });
  test(
    'all-year/all-semester scopes and stored scopes retain exact labels',
    () {
      expect(const ExamScope(0, 0).label, '全部学年 · 全部学期');
      expect(
        ExamScope.fromJson(const ExamScope(2026, 2).toJson()),
        const ExamScope(2026, 2),
      );
      expect(
        () => ExamScope.fromJson({'year': 2026, 'semester': 3}),
        throwsA(isA<ApiException>()),
      );
    },
  );
  test('exam fields preserve seat zero and missing values', () {
    final exam = Exam.fromJson({
      'kcmc': '课程',
      'kssj': '另行通知',
      'zwh': 0,
      'xm': null,
    });
    expect(exam.seat, '0');
    expect(exam.studentName, '');
    expect(exam.start, null);
    expect(Exam.fromJson(exam.toJson()).time, '另行通知');
  });
  test('supported dates validate calendar and retain raw time', () {
    for (final time in [
      '2026-11-16 09:00-11:00',
      '2026年11月16日（周一）09:00-11:00',
      '2026-11-16(09:00-11:00)',
    ]) {
      expect(Exam(course: 'A', time: time).start, DateTime(2026, 11, 16, 9));
    }
    for (final time in [
      '2026-02-30 09:00',
      '2026-11-16 24:00',
      '第十五周 周一 09:00',
      '11月16日 09:00',
    ]) {
      expect(Exam(course: 'A', time: time).start, null);
    }
  });
  test(
    'response sorting and nearest future exam; empty and malformed differ',
    () {
      final result = ExamResult.fromResponse(const ExamScope(2026, 1), {
        'data': [
          {'kcmc': '未知', 'kssj': '另行通知'},
          {'kcmc': '后', 'kssj': '2026-11-17 10:00'},
          {'kcmc': '前', 'kssj': '2026-11-16 09:00'},
        ],
      }, 100);
      expect(result.exams.map((e) => e.course), ['前', '后', '未知']);
      expect(result.next(DateTime(2026, 11, 16, 9, 1))?.course, '后');
      expect(result.next(DateTime(2027, 3, 1)), null);
      // An exam with an explicit end stays "next" while it is in progress.
      final ranged = ExamResult.fromResponse(const ExamScope(2026, 1), {
        'data': [
          {'kcmc': '概率论', 'kssj': '2026-11-20(09:00-11:00)'},
          {'kcmc': '农学概论', 'kssj': '2026-12-22(19:00-20:30)'},
        ],
      }, 100);
      final now = DateTime(2026, 11, 20, 10, 57);
      final first = ranged.exams.first;
      expect(first.end, DateTime(2026, 11, 20, 11));
      expect(first.inProgress(now), isTrue);
      expect(first.countdown(now), '进行中');
      expect(ranged.next(now)?.course, '概率论');
      expect(ranged.remaining(now), 2);
      final after = DateTime(2026, 11, 20, 11, 1);
      expect(first.finished(after), isTrue);
      expect(first.countdown(after), '已结束');
      expect(ranged.next(after)?.course, '农学概论');
      expect(ranged.remaining(after), 1);
      expect(ranged.exams.last.countdown(after), '32 天后');
      expect(
        ranged.exams.last.countdown(DateTime(2026, 12, 21, 8)),
        '明天 19:00',
      );
      expect(const Exam(course: 'A', time: '另行通知').countdown(now), isNull);
      expect(
        ExamResult.fromResponse(const ExamScope(0, 0), {'data': []}, 100).exams,
        isEmpty,
      );
      expect(
        () =>
            ExamResult.fromResponse(const ExamScope(0, 0), {'data': null}, 100),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => ExamResult.fromResponse(const ExamScope(0, 0), {
          'data': [{}],
        }, 100),
        throwsA(isA<ApiException>()),
      );
      expect(ExamResult.fromJson(result.toJson()).exams.first.course, '前');
    },
  );

  test('official exam is restored without legacy login and invalid import retains cache', () async {
    final c = CampusController();
    await ready(c);
    await c.enterApp();
    await c.saveOfficialAcademic(
      OfficialAcademicPage.exams,
      examPayload(),
      term,
    );

    expect(c.examResult!.exams.single.seat, isEmpty);
    expect(c.examResult!.source, 'official');
    expect(c.examScope, const ExamScope(2026, 1));
    await expectLater(
      c.saveOfficialAcademic(
        OfficialAcademicPage.exams,
        examPayload(rowOwner: '20260002'),
        term,
      ),
      throwsA(isA<ApiException>()),
    );
    await expectLater(
      c.saveOfficialAcademic(OfficialAcademicPage.exams, {
        ...examPayload(),
        'rows': [],
      }, term),
      throwsA(isA<ApiException>()),
    );
    expect(c.examResult!.exams.single.course, '示例考试');
    c.dispose();
    final restarted = CampusController();
    await ready(restarted);
    expect(restarted.examResult!.exams.single.room, '二教 A101');
    expect(restarted.examResult!.source, 'official');
    expect(await StorageService.loadExams('different-account'), isNull);
    restarted.dispose();
  });
  test('demo queries do not store personal data', () async {
    final c = CampusController();
    await ready(c);
    c.demo();
    await c.queryExams();
    expect(c.examResult!.exams, isNotEmpty);
    expect(await StorageService.loadExams(owner), null);
    c.dispose();
  });
}

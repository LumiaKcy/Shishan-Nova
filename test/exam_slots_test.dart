import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/exams.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/exam_slots.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/schedule_screen.dart';

// 2026-09-07 是周一。
final _start = DateTime(2026, 9, 7);

ExamSlot? _slot(String time, [DateTime? start]) =>
    examSlots([Exam(course: 'A', time: time)], start ?? _start).firstOrNull;

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<CampusController> _pump(
  WidgetTester tester,
  Size size, {
  double scale = 1,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final c = CampusController();
  addTearDown(c.dispose);
  for (var i = 0; i < 100 && (c.state.restoring || c.state.busy); i++) {
    await tester.pump(const Duration(milliseconds: 2));
  }
  Course course(String name, int day, int start) => Course(
    name: name,
    room: '三教 B201',
    day: day,
    start: start,
    length: 2,
    weeks: const [1, 2],
  );
  await c.addManualCourses([
    course('普通课程', 1, 1),
    course('被盖住的课', 3, 3),
    course('植物学', 4, 5),
  ]);
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
  c.setTeachingStart(monday);
  String on(int offset) =>
      _day(DateTime(monday.year, monday.month, monday.day + 7 + offset));
  c.examResult = ExamResult(const ExamScope(2026, 1), [
    Exam(
      course: '概率论与数理统计',
      name: '期末考试',
      time: '${on(2)}(09:00-11:00)',
      room: '二教 A101',
      seat: '18',
    ),
    Exam(course: '大学英语', time: '${on(4)} 19:00', room: '一教 C2'),
    const Exam(course: '时间待定的考试', time: '另行通知'),
  ], 1);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ListenableBuilder(
          listenable: c,
          builder: (_, _) => ScheduleScreen(controller: c),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.chevron_right_rounded));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('exams land on the nearest periods of the right week and day', () {
    for (final (time, week, day, start, length, aligned) in [
      ('2026-09-07 08:00-09:40', 1, 1, 1, 2, true),
      ('2026-11-18(09:00-11:00)', 11, 3, 2, 2, false),
      ('2026-12-22(19:00-20:30)', 16, 2, 9, 2, false),
      ('2026-12-20 14:00-16:00', 15, 7, 5, 2, false),
      ('2026-12-20 13:00-14:00', 15, 7, 5, 1, false),
      ('2026-12-20 12:00-12:30', 15, 7, 4, 1, false),
      ('2026-12-20 23:00-23:30', 15, 7, 12, 1, false),
    ]) {
      final s = _slot(time)!;
      expect(
        (s.week, s.day, s.start, s.length, s.aligned),
        (week, day, start, length, aligned),
        reason: time,
      );
    }
  });

  test('a missing end is not invented', () {
    final s = _slot('2026-11-16 19:00')!;
    expect((s.start, s.length, s.to), (9, 1, null));
    expect(s.time, '19:00 开始');
  });

  test('unknown times and dates outside the term are left out', () {
    expect(_slot('另行通知'), isNull);
    expect(_slot('2026-09-01 09:00-11:00'), isNull);
    expect(_slot('2027-09-01 09:00-11:00'), isNull);
    expect(
      examSlots([const Exam(course: 'A', time: '2026-11-16 09:00')], null),
      isEmpty,
    );
  });

  for (final size in const [Size(390, 900), Size(1180, 700), Size(700, 1060)]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('exams show with their real time at $size x$scale', (
        tester,
      ) async {
        await _pump(tester, size, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('概率论与数理统计'), findsOneWidget);
        expect(
          find.text(size.width < 600 ? '09:00\n–11:00' : '09:00–11:00'),
          findsOneWidget,
        );
        expect(
          find.text(size.width < 600 ? '19:00\n开始' : '19:00 开始'),
          findsOneWidget,
        );
        expect(find.text('时间待定的考试'), findsNothing);
      });
    }
  }

  testWidgets('exam details explain the snapping and reach the hidden course', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, const Size(1180, 900));
    expect(
      find.bySemanticsLabel('考试，概率论与数理统计，09:00–11:00，二教 A101'),
      findsOneWidget,
    );
    handle.dispose();
    await tester.tap(find.text('概率论与数理统计'));
    await tester.pumpAndSettle();
    expect(find.textContaining('显示在最近的第 2–3 节'), findsOneWidget);
    expect(find.text('座位号 18'), findsOneWidget);
    await tester.tap(find.textContaining('点按查看'));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the timetable follows a new exam query and clears with it', (
    tester,
  ) async {
    final c = await _pump(tester, const Size(390, 900));
    c.examResult = null;
    c.dismissMessage();
    await tester.pumpAndSettle();
    expect(find.text('概率论与数理统计'), findsNothing);
    expect(find.text('普通课程'), findsOneWidget);
  });
}

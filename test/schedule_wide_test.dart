import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/schedule_screen.dart';

Course _course(
  String name,
  String room,
  int day,
  int start, {
  int length = 2,
  List<int> weeks = const [1, 2, 3],
}) => Course(
  name: name,
  room: room,
  teacher: '教师甲',
  day: day,
  start: start,
  length: length,
  weeks: weeks,
  assessment: '考试',
);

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
  await c.addManualCourses([
    _course('植物学', '三教 B203', 1, 1),
    _course('体育', '风雨操场', 1, 5, length: 1),
    _course('高等数学 A', '一教 A102', 2, 3),
    _course('线性代数', '四教 D404', 2, 4),
    _course('毛泽东思想和中国特色社会主义理论体系概论', '信息楼 402', 3, 5),
    _course('植物生理学实验', '第一综合楼 C305', 4, 6, length: 3),
    _course('形势与政策', '', 5, 9, length: 1),
    _course('大学体育', '东运动场', 5, 11),
  ]);
  final now = DateTime.now();
  c.setTeachingStart(DateTime(now.year, now.month, now.day - now.weekday + 1));
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => ScheduleScreen(controller: c),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final size in const [Size(1180, 700), Size(700, 1060), Size(620, 500)]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('wide timetable lays out at $size x$scale', (tester) async {
        await _pump(tester, size, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('添加课程'), findsOneWidget);
        expect(find.text('风雨操场'), findsOneWidget);
      });
    }
  }

  testWidgets('a landscape tablet shows all twelve periods at once', (
    tester,
  ) async {
    await _pump(tester, const Size(1180, 700));
    expect(
      tester.getRect(find.byIcon(Icons.more_vert_rounded)).right,
      greaterThan(1140),
    );
    expect(tester.getRect(find.text('12')).bottom, lessThan(700));
  });

  testWidgets('weekday header stays while the courses scroll', (tester) async {
    await _pump(tester, const Size(1000, 500));
    final header = find.textContaining('周一');
    final before = tester.getRect(header);
    final course = tester.getRect(find.text('植物学'));
    await tester.drag(find.text('植物学'), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getRect(header), before);
    expect(tester.getRect(find.text('植物学')).top, lessThan(course.top));
  });

  testWidgets('changing week offers the way back and keeps rotation', (
    tester,
  ) async {
    await _pump(tester, const Size(1180, 700));
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    expect(find.byTooltip('添加课程'), findsNothing);
    tester.view.physicalSize = const Size(1180, 700);
    await tester.pumpAndSettle();
    await tester.tap(find.text('回到本周'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 周'), findsOneWidget);
    expect(find.text('回到本周'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a landscape phone keeps the scrolling phone layout', (
    tester,
  ) async {
    await _pump(tester, const Size(800, 340));
    expect(find.byTooltip('添加课程'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

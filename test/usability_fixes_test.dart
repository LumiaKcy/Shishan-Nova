import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/score_controller.dart';
import 'package:shishan_campus/main.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/course_catalog_screen.dart';
import 'package:shishan_campus/views/schedule_screen.dart';
import 'package:shishan_campus/views/score_screen.dart';

Future<void> _waitReady(CampusController c) async {
  for (var i = 0; i < 100 && (c.state.restoring || c.state.busy); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

Widget _host(CampusController c, Widget Function() child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(
    body: ListenableBuilder(listenable: c, builder: (_, _) => child()),
  ),
);

String _fieldText(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('course blocks show the classroom at text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1400);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final c = CampusController();
      await tester.runAsync(() => _waitReady(c));
      Course course(String name, String room, int day, int length, int week) =>
          Course(
            name: name,
            room: room,
            day: day,
            start: 1,
            length: length,
            weeks: [week],
            assessment: '考试',
          );
      await c.addManualCourses([
        course('体育', '风雨操场', 1, 1, 1),
        course('马克思主义基本原理概论', '三教 B201', 2, 2, 1),
        course('植物生理学实验', '第一综合楼 C305', 3, 3, 1),
        course('毕业论文设计', '逸夫楼 A101', 4, 4, 1),
        // 本周课与非本周课重叠，两枚角标同时出现。
        course('高等数学', '一教 A102', 5, 2, 1),
        course('线性代数与空间解析几何', '四教 D404', 5, 2, 2),
      ]);
      await tester.pumpWidget(_host(c, () => ScheduleScreen(controller: c)));
      await tester.pumpAndSettle();
      while (find.text('第 1 周').evaluate().isEmpty) {
        await tester.tap(find.byIcon(Icons.chevron_left_rounded));
        await tester.pumpAndSettle();
      }

      for (final room in [
        '风雨操场',
        '三教 B201',
        '第一综合楼 C305',
        '逸夫楼 A101',
        '一教 A102',
      ]) {
        expect(find.text('@$room'), findsOneWidget, reason: room);
      }
      expect(tester.takeException(), isNull);

      // 直接触发开关：测试字体偏宽，大字号下菜单自身会溢出，与格子排版无关。
      tester
          .widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>))
          .onSelected!('toggleOthers');
      await tester.pumpAndSettle();
      expect(find.text('@四教 D404'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }

  testWidgets('score filter chips open menus and can return to all', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.reset);
    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    c.demo();
    await tester.pumpWidget(_host(c, () => ScoreScreen(controller: c)));
    await tester.pumpAndSettle();

    Future<void> choose(String chip, String option) async {
      // 点击由外层菜单按钮接收，标签本身不参与命中。
      await tester.tap(
        find.ancestor(
          of: find.text(chip),
          matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    final category = c.state.snapshot!.scores
        .map((s) => s.category.trim())
        .firstWhere((v) => v.isNotEmpty);
    await choose('全部课程性质', category);
    expect(c.scoreTools.category, category);
    await choose(category, '全部课程性质');
    expect(c.scoreTools.category, isNull);
    await choose('全部成绩', '未通过');
    expect(c.scoreTools.status, ScoreStatus.failed);
    await choose('原始顺序', '分数从高到低');
    expect(c.scoreTools.sort, ScoreSort.scoreDesc);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('clearing or resetting the score search empties the field', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.reset);
    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    c.demo();
    await tester.pumpWidget(_host(c, () => ScoreScreen(controller: c)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '数学');
    await tester.pump();
    expect(c.scoreTools.query, '数学');
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(c.scoreTools.query, isEmpty);
    expect(_fieldText(tester), isEmpty);

    await tester.enterText(find.byType(TextField), '英语');
    await tester.pump();
    await tester.tap(find.text('重置筛选'));
    await tester.pump();
    expect(_fieldText(tester), isEmpty);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('clearing the course catalog search empties the field', (
    tester,
  ) async {
    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    c.demo();
    await tester.pumpWidget(
      MaterialApp(home: CourseCatalogScreen(controller: c)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '植物');
    await tester.pump();
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(_fieldText(tester), isEmpty);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('system controls stay Chinese under an English locale', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const ShishanApp());
    await tester.pump();
    final context = tester.element(find.byType(Scaffold).first);
    final texts = MaterialLocalizations.of(context);
    expect(texts.cancelButtonLabel, '取消');
    expect(texts.formatMonthYear(DateTime(2026, 9)), '2026年9月');
  });
}

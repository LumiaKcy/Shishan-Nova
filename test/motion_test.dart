import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/theme/motion.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/components.dart';
import 'package:shishan_campus/views/exam_screen.dart';
import 'package:shishan_campus/views/loading_views.dart';
import 'package:shishan_campus/views/schedule_screen.dart';

Future<void> _waitReady(CampusController c) async {
  for (var i = 0; i < 100 && (c.state.restoring || c.state.busy); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

Course _weekly(int week) => Course(
  name: '课程$week',
  room: '一教',
  day: 3,
  start: 1,
  length: 2,
  weeks: [week],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<CampusController> openSchedule(
    WidgetTester tester, {
    bool reduced = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    if (reduced) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    await c.addManualCourses([for (var w = 1; w <= 30; w++) _weekly(w)]);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => ScheduleScreen(controller: c),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    while (find.text('第 1 周').evaluate().isEmpty) {
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
    }
    return c;
  }

  testWidgets('week changes by swipe and arrows, one haptic per change', (
    tester,
  ) async {
    final c = await openSchedule(tester);
    var haptics = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.arguments == 'HapticFeedbackType.selectionClick') haptics++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    // 打开后第一次点箭头就要滑动：途中两周同时可见。
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('课程1'), findsOneWidget);
    expect(find.text('课程2'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('课程1'), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('课程1'), findsOneWidget);
    haptics = 0;

    await tester.fling(find.byType(PageView), const Offset(-250, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    expect(find.text('课程2'), findsOneWidget);
    expect(find.text('课程1'), findsNothing);
    expect(haptics, 1);

    // 拖一小段又松手，留在原来那一周。
    await tester.drag(find.byType(PageView), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    expect(haptics, 1);

    // 动画没结束就连点，最终停在最后一次的目标。
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pumpAndSettle();
    expect(find.text('第 6 周'), findsOneWidget);
    expect(find.text('课程6'), findsOneWidget);
    expect(haptics, 5);

    // 翻页途中被手指接住往回拖，标题与课程保持一致。
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.fling(find.byType(PageView), const Offset(250, 0), 900);
    await tester.pumpAndSettle();
    final shown = [
      for (var w = 1; w <= 30; w++)
        if (find.text('课程$w').evaluate().isNotEmpty) w,
    ];
    expect(shown, hasLength(1));
    expect(find.text('第 ${shown.single} 周'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('reduced motion changes week without sliding', (tester) async {
    final c = await openSchedule(tester, reduced: true);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.text('课程2'), findsOneWidget);
    expect(find.text('课程1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('exam details grow from the row and keep the list position', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 560);
    addTearDown(tester.view.reset);
    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    c.demo();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ExamScreen(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.text('植物学（示例）').first;
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(row);

    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // 展开途中列表仍在下面。
    expect(find.byType(ExamDetails), findsOneWidget);
    expect(find.byType(SegmentItem), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.byType(SegmentItem), findsNothing);

    await tester.tap(find.byTooltip('返回考试列表'));
    await tester.pumpAndSettle();
    expect(find.byType(ExamDetails), findsNothing);
    expect(tester.getTopLeft(find.text('植物学（示例）').first), before);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('pressed rows round their corners and spring back', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SegmentItem(
            index: 1,
            count: 3,
            onClick: () => taps++,
            child: const Text('行'),
          ),
        ),
      ),
    );
    double radius() =>
        (tester
                    .widget<Material>(
                      find.descendant(
                        of: find.byType(MorphInk),
                        matching: find.byType(Material),
                      ),
                    )
                    .borderRadius!
                as BorderRadius)
            .topLeft
            .x;
    expect(radius(), 6);
    final press = await tester.startGesture(tester.getCenter(find.text('行')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 600));
    expect(radius(), closeTo(16, .5));
    await press.up();
    await tester.pumpAndSettle();
    expect(radius(), closeTo(6, .1));
    expect(taps, 1);
  });

  testWidgets('tab switch fades in and keeps the state of hidden pages', (
    tester,
  ) async {
    Widget app(int index) => MaterialApp(
      home: Scaffold(
        body: FadeIndexedStack(
          index: index,
          children: const [TextField(), Text('第二页')],
        ),
      ),
    );
    await tester.pumpWidget(app(0));
    await tester.enterText(find.byType(TextField), '保留');
    await tester.pumpWidget(app(1));
    double opacity() => tester
        .widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(FadeIndexedStack),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;
    await tester.pump(const Duration(milliseconds: 30));
    expect(opacity(), lessThan(1));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await tester.pumpWidget(app(0));
    await tester.pumpAndSettle();
    expect(find.text('保留'), findsOneWidget);
  });

  testWidgets('rolling number starts settled and rolls to the new value', (
    tester,
  ) async {
    Widget app(double? v) => MaterialApp(home: RollingNumber(value: v));
    await tester.pumpWidget(app(3));
    expect(find.text('3.00'), findsOneWidget);
    await tester.pumpWidget(app(4));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('3.00'), findsNothing);
    expect(find.text('4.00'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('4.00'), findsOneWidget);
    await tester.pumpWidget(app(null));
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('loader stands still when motion is reduced', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MaterialApp(home: MorphLoader()));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';

import 'package:shishan_campus/services/schedule_widget.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/rub_screen.dart';
import 'package:shishan_campus/views/schedule_screen.dart';

Future<void> _waitReady(CampusController c) async {
  for (var i = 0; i < 100 && (c.state.restoring || c.state.busy); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'ScheduleScreen has zero overflow at 390dp with 1.0x and 1.6x text scale',
    (tester) async {
      for (final scale in [1.0, 1.6]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final c = CampusController();
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: c,
                  builder: (_, _) => ScheduleScreen(controller: c),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        c.demo();
        await tester.pumpAndSettle();

        expect(find.text('午休'), findsOneWidget);
        expect(find.text('晚休'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        c.dispose();
      }
    },
  );

  test('manual courses CRUD, selective clear, re-import preserve/overwrite and widget sync', () async {
    await StorageService.rememberEntry();
    final c = CampusController();
    await _waitReady(c);

    final term = const Term(2026, 1);
    await c.addManualCourses([
      const Course(
        name: '农学专题研讨',
        room: '一教 201',
        teacher: '李老师',
        day: 2,
        start: 3,
        length: 2,
        weeks: [1, 2, 3],
      ),
      const Course(
        name: '农学专题研讨',
        room: '实验楼 102',
        teacher: '李老师',
        day: 4,
        start: 5,
        length: 2,
        weeks: [1, 2, 3],
      ),
    ], term: term);

    expect(c.state.snapshot?.courses.length, 2);
    expect(c.state.snapshot?.courses.every((e) => e.manual), isTrue);

    // Independent mode manual timetable syncs to desktop widget payload.
    final payload =
        jsonDecode(scheduleWidgetPayload(c.state)) as Map<String, dynamic>;
    expect(payload['ready'], isTrue);
    expect((payload['courses'] as List).length, 2);

    // Edit first slot
    final first = c.state.snapshot!.courses.first;
    await c.updateCourse(first, first.copyWith(room: '一教 305'));
    expect(c.state.snapshot!.courses.first.room, '一教 305');

    // Restart persists manual courses
    c.dispose();
    final restarted = CampusController();
    await _waitReady(restarted);
    expect(restarted.state.snapshot?.courses.length, 2);
    expect(restarted.state.snapshot?.courses.first.room, '一教 305');

    final officialPayload = <String, dynamic>{
      'complete': true,
      'studentId': '20260001',
      ...term.toJson(),
      'courses': [
        const Course(
          name: '土壤学',
          room: '二教 A101',
          teacher: '周老师',
          day: 1,
          start: 1,
          length: 2,
          weeks: [1, 2, 3, 4],
        ).toJson(),
      ],
      'unscheduled': <Map<String, dynamic>>[],
    };
    await restarted.saveOfficialTimetable(
      officialPayload,
      term,
      overwriteManual: false,
    );
    await _waitReady(restarted);
    expect(restarted.state.snapshot?.courses.length, 3);
    expect(restarted.state.snapshot?.courses.where((e) => e.manual).length, 2);

    // Clear only manual courses
    await restarted.clearManualCourses();
    expect(restarted.state.snapshot?.courses.length, 1);
    expect(restarted.state.snapshot?.courses.first.name, '土壤学');

    // Re-add manual and test overwriteManual: true
    await restarted.addManualCourses([
      const Course(name: '旁听课', day: 3, start: 1, length: 2, weeks: [1]),
    ], term: term);
    expect(restarted.state.snapshot?.courses.length, 2);
    await restarted.saveOfficialTimetable(
      officialPayload,
      term,
      overwriteManual: true,
    );
    await _waitReady(restarted);
    expect(restarted.state.snapshot?.courses.length, 1);
    expect(restarted.state.snapshot?.courses.first.manual, isFalse);

    // Delete single course and clear all
    await restarted.deleteCourse(restarted.state.snapshot!.courses.first);
    expect(restarted.state.snapshot?.courses, isEmpty);
    await restarted.clearAllCourses();
    expect(restarted.state.snapshot?.tableAt, 0);
    restarted.dispose();
  });

  test('course color override, block opacity and background path persist across restart', () async {
    final tempDir = await Directory.systemTemp.createTemp('shishan_bg_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final bgFile = File('${tempDir.path}/schedule_bg_test.img');
    await bgFile.writeAsBytes([1, 2, 3, 4]);

    final c = CampusController();
    await _waitReady(c);

    await c.setCourseColor('植物学', 3);
    await c.setCourseBlockOpacity(0.75);
    await c.setScheduleBackground(bgFile.path);
    expect(c.toneForCourse('植物学'), courseTones[3]);
    expect(c.courseBlockOpacity, 0.75);
    expect(c.scheduleBgPath, bgFile.path);
    c.dispose();

    final restarted = CampusController();
    await _waitReady(restarted);
    expect(restarted.toneForCourse('植物学'), courseTones[3]);
    expect(restarted.courseBlockOpacity, 0.75);
    expect(restarted.scheduleBgPath, bgFile.path);

    await restarted.setCourseColor('植物学', null);
    await restarted.setScheduleBackground(null);
    expect(restarted.courseColorOverrides, isEmpty);
    expect(restarted.scheduleBgPath, isNull);
    restarted.dispose();
  });

  testWidgets('overlapping courses show badge and list all courses in sheet', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final c = CampusController();
    await tester.runAsync(() => _waitReady(c));
    await c.addManualCourses([
      const Course(
        name: '主修课A',
        room: '一教 101',
        day: 1,
        start: 1,
        length: 2,
        weeks: [1],
      ),
      const Course(
        name: '旁听课B',
        room: '二教 202',
        day: 1,
        start: 1,
        length: 2,
        weeks: [1],
      ),
    ]);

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

    expect(find.text('重叠+1'), findsWidgets);
    await tester.tap(find.text('旁听课B').first);
    await tester.pumpAndSettle();

    expect(find.text('主修课A'), findsWidgets);
    expect(find.text('旁听课B'), findsWidgets);
    expect(find.text('编辑'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
    'RubScreen can add audited course arrangement to personal schedule',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final c = CampusController();
      await tester.runAsync(() => _waitReady(c));
      c.demo();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RubScreen(controller: c),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '植物');
      await tester.tap(find.text('搜索课程').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('植物学（示例）'));
      await tester.pumpAndSettle();

      final addButton = find.text('加入个人课表');
      await tester.scrollUntilVisible(
        addButton,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(find.text('加入「植物学（示例）」'), findsOneWidget);
      await tester.tap(find.text('加入课表'));
      await tester.pumpAndSettle();

      expect(
        c.state.snapshot?.courses.any(
          (course) => course.name == '植物学（示例）' && course.manual,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'ScheduleCourseEditorScreen creates multi-slot course from empty schedule',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await StorageService.rememberEntry();
      final c = CampusController();
      await tester.runAsync(() => _waitReady(c));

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

      await tester.tap(find.text('手动添加课程'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, '课程名称 *'),
        '农业气象学',
      );
      await tester.tap(find.text('添加时间段'));
      await tester.pumpAndSettle();

      expect(find.text('时间段 2'), findsOneWidget);
      // Change slot 2 weekday to 周三 so there is no self-overlap
      await tester.tap(find.text('周一').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('周三').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(
        c.state.snapshot?.courses.where((e) => e.name == '农业气象学').length,
        2,
      );
      expect(find.text('第 1 周'), findsOneWidget);

      // Add a conflicting course via the ⋮ menu -> 手动添加课程 and verify conflict warning dialog
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('手动添加课程'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, '课程名称 *'),
        '冲突测试课',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('检测到时间冲突'), findsOneWidget);
      await tester.tap(find.text('仍然保存'));
      await tester.pumpAndSettle();
      expect(c.state.snapshot?.courses.any((e) => e.name == '冲突测试课'), isTrue);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}

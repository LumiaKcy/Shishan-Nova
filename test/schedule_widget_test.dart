import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/schedule_widget.dart';
import 'package:shishan_campus/views/account_screen.dart';
import 'package:shishan_campus/views/schedule_widget_screen.dart';

void main() {
  final snapshot = Snapshot(
    term: const Term(2026, 1),
    startDate: DateTime(2026, 9, 7),
    tableAt: 1,
    courses: const [
      Course(
        name: '大学英语',
        room: '人文楼 305',
        day: 3,
        start: 7,
        length: 2,
        weeks: [1, 2, 10],
      ),
      Course(name: '高等数学 A', room: '一教 A102', day: 3, start: 3, length: 2),
      Course(name: '植物学', day: 1, start: 1, length: 2),
      Course(name: '超出节次', day: 2, start: 13, length: 1),
    ],
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'widget payload carries only display fields, sorted, with computed times',
    () {
      final p = jsonDecode(
        scheduleWidgetPayload(UiState(restoring: false, snapshot: snapshot)),
      ) as Map<String, dynamic>;
      expect(p['ready'], isTrue);
      expect(p['start'], '2026-09-07');
      final courses = (p['courses'] as List).cast<Map<String, dynamic>>();
      // 无法换算时间的课不进入小部件；按星期、开始时间排序。
      expect(courses.map((c) => c['n']), ['植物学', '高等数学 A', '大学英语']);
      expect(courses[1], {
        'n': '高等数学 A',
        'r': '一教 A102',
        'd': 3,
        's': 3,
        'f': '10:00',
        't': '11:40',
        'w': <int>[],
      });
      expect(courses[2]['w'], [1, 2, 10]);
      expect(courses[2]['t'], '18:10');
      // 不含账号或其他个人数据。
      final raw = scheduleWidgetPayload(
        UiState(restoring: false, snapshot: snapshot),
      );
      expect(raw.contains('"u"'), isFalse);
    },
  );

  test(
    'widget payload is empty for demo or not yet imported, available offline',
    () {
      Map<String, dynamic> of(UiState s) =>
          jsonDecode(scheduleWidgetPayload(s)) as Map<String, dynamic>;
      expect(of(UiState(restoring: false, demo: true, snapshot: snapshot)), {
        'v': 1,
        'ready': false,
      });
      expect(
        of(UiState(restoring: false, snapshot: snapshot))['ready'],
        isTrue,
      );
      expect(
        of(
          UiState(
            restoring: false,

            snapshot: Snapshot(term: const Term(2026, 1)),
          ),
        ),
        {'v': 1, 'ready': false},
      );
      expect(of(const UiState(restoring: false)), {'v': 1, 'ready': false});
    },
  );

  test('missing start date is passed through as null', () {
    final p = jsonDecode(
      scheduleWidgetPayload(
        UiState(
          restoring: false,

          snapshot: Snapshot(
            term: const Term(2026, 1),
            tableAt: 1,
            courses: snapshot.courses,
          ),
        ),
      ),
    ) as Map<String, dynamic>;
    expect(p['start'], isNull);
    expect((p['courses'] as List).length, 3);
  });

  testWidgets(
    'ScheduleWidgetSync bridge queries status, syncs before pin, and opens settings',
    (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ScheduleWidgetSync.channel,
        (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'status':
              return {'canPin': true, 'smallCount': 1, 'mediumCount': 2};
            case 'update':
              return null;
            case 'pin':
              expect(call.arguments, {'size': 'medium'});
              return true;
            case 'openSettings':
              return true;
            default:
              return null;
          }
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          ScheduleWidgetSync.channel,
          null,
        ),
      );

      final status = await ScheduleWidgetSync.fetchStatus();
      expect(status.canPin, isTrue);
      expect(status.smallCount, 1);
      expect(status.mediumCount, 2);

      final pinned = await ScheduleWidgetSync.pinWidget(
        ScheduleWidgetSize.medium,
        state: UiState(restoring: false, snapshot: snapshot),
      );
      expect(pinned, isTrue);
      expect(calls, ['status', 'update', 'pin']);

      expect(await ScheduleWidgetSync.openAppSettings(), isTrue);
      expect(calls.last, 'openSettings');
    },
  );

  testWidgets(
    'ScheduleWidgetScreen shows specs, Xiaomi guide, and honest pin feedback',
    (tester) async {
      var smallCount = 0;
      const mediumCount = 0;
      var openedSettings = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ScheduleWidgetSync.channel,
        (call) async {
          switch (call.method) {
            case 'status':
              return {
                'canPin': true,
                'smallCount': smallCount,
                'mediumCount': mediumCount,
              };
            case 'update':
              return null;
            case 'pin':
              final size = (call.arguments as Map)['size'];
              if (size == 'small') {
                smallCount++;
              }
              // medium 故意不增加 count，模拟小米拦截「桌面快捷方式」时的静默忽略。
              return true;
            case 'openSettings':
              openedSettings++;
              return true;
            default:
              return null;
          }
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          ScheduleWidgetSync.channel,
          null,
        ),
      );

      final controller = CampusController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(home: ScheduleWidgetScreen(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text('下一节课'), findsOneWidget);
      expect(find.text('今日课表'), findsOneWidget);

      final addButtons = find.text('添加到桌面');
      expect(addButtons, findsNWidgets(2));

      await tester.tap(addButtons.at(0));
      await tester.pumpAndSettle();
      expect(find.text('桌面已放置 1 个'), findsOneWidget);
      expect(find.textContaining('已将「下一节课'), findsOneWidget);

      await tester.tap(addButtons.at(1));
      await tester.pumpAndSettle();
      expect(find.textContaining('桌面快捷方式'), findsWidgets);

      final settingsBtn = find.textContaining('打开系统应用信息');
      await tester.scrollUntilVisible(
        settingsBtn,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('安卓小部件'), findsWidgets);
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      expect(openedSettings, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('AccountScreen navigates to ScheduleWidgetScreen via 桌面小部件 row', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ScheduleWidgetSync.channel,
      (call) async => call.method == 'status'
          ? {'canPin': false, 'smallCount': 0, 'mediumCount': 0}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ScheduleWidgetSync.channel,
        null,
      ),
    );

    final controller = CampusController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AccountScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.text('桌面小部件');
    await tester.scrollUntilVisible(
      entry,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byType(ScheduleWidgetScreen), findsOneWidget);
    expect(find.text('可用规格'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

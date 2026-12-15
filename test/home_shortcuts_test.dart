import 'package:flutter/material.dart';
import 'package:shishan_campus/views/library_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/models/exams.dart';
import 'package:shishan_campus/models/service_catalog.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/main_scaffold.dart';
import 'package:shishan_campus/views/today_screen.dart';
import 'package:shishan_campus/views/free_room_screen.dart';
import 'package:shishan_campus/views/power_screen.dart';
import 'package:shishan_campus/views/clubs_screen.dart';
import 'package:shishan_campus/views/campus_services_screen.dart';
import 'package:shishan_campus/views/service_catalog_view.dart';
import 'package:shishan_campus/theme/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('saved home services: default when unset, keep explicit empty, drop unknown/duplicates', () {
    expect(normalizeHomeServices(null), defaultHomeServices);
    expect(normalizeHomeServices([]), isEmpty);
    expect(normalizeHomeServices(['clubs', 'future', 'clubs', 'power']), [
      ServiceEntry.clubs,
      ServiceEntry.power,
    ]);
    expect(defaultHomeServices.length, 7);
    expect(ServiceEntry.values.length, 22);
    expect(normalizeHomeServices(['seats', 'power', 'library']), [
      ServiceEntry.power,
      ServiceEntry.library,
    ]);
    expect(normalizeHomeServices(['seats']), [ServiceEntry.library]);
    expect(ServiceEntry.library.matches('座位预约'), isTrue);
    expect(ServiceEntry.power.matches('电'), isTrue);
    expect(ServiceEntry.power.matches('借阅'), isFalse);
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'home shows chosen shortcuts plus all-services entry at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = CampusController();
        final g = GuideController();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MainScaffold(controller: c, guideController: g),
          ),
        );
        await tester.pumpAndSettle();
        c.demo();
        await tester.pumpAndSettle();
        Finder shortcut(String text) => find.descendant(
          of: find.byType(TodayScreen),
          matching: find.text(text),
        );
        for (final s in defaultHomeServices) {
          expect(shortcut(s.title), findsOneWidget);
        }
        expect(shortcut('全部服务'), findsOneWidget);
        // 课表、成绩已在底栏/侧栏，首页默认不重复。
        expect(shortcut('课表'), findsNothing);
        final targets = <String, Type>{
          '空教室': FreeRoomScreen,
          '宿舍电量': PowerScreen,
          '图书馆': LibraryScreen,
          '全部服务': CampusServicesScreen,
        };
        for (final entry in targets.entries) {
          await tester.ensureVisible(shortcut(entry.key));
          await tester.pumpAndSettle();
          await tester.tap(shortcut(entry.key));
          await tester.pumpAndSettle();
          expect(find.byType(entry.value), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
        await c.setHomeServices([ServiceEntry.exams]);
        c.selectExamScope(const ExamScope(2025, 2));
        await tester.pumpAndSettle();
        await tester.ensureVisible(shortcut('考试'));
        await tester.pumpAndSettle();
        await tester.tap(shortcut('考试'));
        await tester.pumpAndSettle();
        expect(find.text('查询考试'), findsOneWidget);
        expect(c.examScope, const ExamScope(2025, 2));
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        g.dispose();
      },
    );
  }

  testWidgets(
    'edit home shortcuts: add, remove, save, persist; back discards',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = CampusController();
      final g = GuideController();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MainScaffold(controller: c, guideController: g),
        ),
      );
      await tester.pumpAndSettle();
      c.demo();
      await tester.pumpAndSettle();
      Finder shortcut(String text) => find.descendant(
        of: find.byType(TodayScreen),
        matching: find.text(text),
      );
      final edit = find.descendant(
        of: find.byType(TodayScreen),
        matching: find.text('编辑'),
      );
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.byType(HomeServicesEditor), findsOneWidget);
      await tester.tap(find.byTooltip('从首页移除宿舍电量'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip('加到首页社团'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('加到首页社团'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeServicesEditor), findsNothing);
      expect(c.homeServices.contains(ServiceEntry.power), isFalse);
      expect(c.homeServices.last, ServiceEntry.clubs);
      expect(await StorageService.loadHomeServices(), c.homeServices);
      await tester.ensureVisible(shortcut('社团'));
      await tester.pumpAndSettle();
      expect(shortcut('宿舍电量'), findsNothing);
      await tester.tap(shortcut('社团'));
      await tester.pumpAndSettle();
      expect(find.byType(ClubsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      // 未保存的修改在返回时丢弃。
      final saved = List.of(c.homeServices);
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复默认'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(c.homeServices, saved);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      g.dispose();
    },
  );

  testWidgets('campus services search filters across groups', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = CampusController();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: CampusServicesScreen(
          controller: c,
          onOpenScores: () {},
          onOpenExams: () {},
          onOpenGuides: () {},
          onOpenCatalog: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('学业'), findsOneWidget);
    await tester.enterText(find.byType(SearchBar), '借阅');
    await tester.pumpAndSettle();
    expect(find.text('我的借阅'), findsNothing);
    expect(find.text('校园攻略'), findsOneWidget);
    expect(find.text('图书馆'), findsOneWidget);
    expect(find.text('宿舍电量'), findsNothing);
    expect(find.text('学业'), findsNothing);
    await tester.enterText(find.byType(SearchBar), '不存在的服务');
    await tester.pumpAndSettle();
    expect(find.textContaining('没有找到'), findsOneWidget);
    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pumpAndSettle();
    expect(find.text('学业'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}

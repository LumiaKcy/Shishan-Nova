import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/models/home_layout.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/navigation_icon.dart';
import 'package:shishan_campus/views/home_layout_screen.dart';
import 'package:shishan_campus/views/main_scaffold.dart';
import 'package:shishan_campus/views/today_screen.dart';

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
  test('order drops unknown and duplicate IDs and appends missing modules for upgrades', () {
    expect(
      normalizeHomeOrder([
        'shortcuts',
        'future-module',
        'shortcuts',
        'overview',
      ]),
      [
        HomeModule.shortcuts,
        HomeModule.overview,
        HomeModule.arrangements,
        HomeModule.exams,
        HomeModule.unscheduled,
      ],
    );
    expect(normalizeHomeOrder(null), defaultHomeOrder);
    expect(
      () => normalizeHomeOrder([]).add(HomeModule.overview),
      throwsUnsupportedError,
    );
  });
  test(
    'tablet columns retain assignments while conditional modules disappear',
    () {
      final order = normalizeHomeOrder([
        'shortcuts',
        'overview',
        'exams',
        'arrangements',
        'unscheduled',
      ]);
      expect(
        homeModuleColumns(order, {
          HomeModule.shortcuts,
          HomeModule.overview,
          HomeModule.arrangements,
        }),
        [
          [HomeModule.shortcuts],
          [HomeModule.overview, HomeModule.arrangements],
        ],
      );
      expect(homeModuleColumns(order, HomeModule.values.toSet()), [
        [HomeModule.shortcuts, HomeModule.exams, HomeModule.unscheduled],
        [HomeModule.overview, HomeModule.arrangements],
      ]);
    },
  );
  test('saved order survives restart and clearing account data', () async {
    final c = CampusController();
    await ready(c);
    final order = normalizeHomeOrder(['shortcuts', 'exams', 'overview']);
    await c.setHomeOrder(order);
    c.dispose();
    await StorageService.clearAll();
    final restarted = CampusController();
    await ready(restarted);
    expect(restarted.homeOrder, order);
    restarted.dispose();
  });
  test(
    'malformed preference falls back without preventing account restoration',
    () async {
      SharedPreferences.setMockInitialValues({'campus_home_order': 'invalid'});
      final c = CampusController();
      await ready(c);
      expect(c.homeOrder, defaultHomeOrder);
      c.dispose();
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'edit and restore home order at $width with accessible arrows',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = CampusController();
        final g = GuideController();
        await tester.pumpWidget(
          MaterialApp(
            home: MainScaffold(controller: c, guideController: g),
          ),
        );
        await tester.pumpAndSettle();
        c.demo();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('首页管理'));
        await tester.pumpAndSettle();
        // 默认顺序：今日课程、今天的安排、常用功能……；上移两次到最前。
        await tester.tap(find.byTooltip('上移常用功能'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('上移常用功能'));
        await tester.pumpAndSettle();
        expect(c.homeOrder, defaultHomeOrder);
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeLayoutScreen), findsNothing);
        expect(c.homeOrder.first, HomeModule.shortcuts);
        final shortcuts = find.byKey(const ValueKey('home-module-shortcuts'));
        final overview = find.byKey(const ValueKey('home-module-overview'));
        if (width < 600) {
          final scrollable = find
              .descendant(
                of: find.byType(TodayScreen),
                matching: find.byType(Scrollable),
              )
              .first;
          final start =
              tester.getTopLeft(shortcuts).dy +
              tester.state<ScrollableState>(scrollable).position.pixels;
          await tester.scrollUntilVisible(
            overview,
            400,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          final end =
              tester.getTopLeft(overview).dy +
              tester.state<ScrollableState>(scrollable).position.pixels;
          expect(start, lessThan(end));
        } else {
          expect(
            tester.getTopLeft(shortcuts).dx,
            lessThan(tester.getTopLeft(overview).dx),
          );
        }
        expect(await StorageService.loadHomeOrder(), c.homeOrder);
        await tester.tap(find.byTooltip('首页管理'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('恢复默认布局'));
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(c.homeOrder, defaultHomeOrder);
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        g.dispose();
      },
    );
  }
  testWidgets('drag reorders draft and leaving without saving discards it', (
    tester,
  ) async {
    final c = CampusController();
    final g = GuideController();
    await tester.pumpWidget(
      MaterialApp(
        home: MainScaffold(controller: c, guideController: g),
      ),
    );
    await tester.pumpAndSettle();
    c.demo();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('首页管理'));
    await tester.pumpAndSettle();
    await tester.drag(find.byTooltip('拖动今日课程'), const Offset(0, 250));
    await tester.pumpAndSettle();
    final firstTile = find
        .descendant(
          of: find.byType(ReorderableListView),
          matching: find.byType(ListTile),
        )
        .first;
    expect(
      find.descendant(of: firstTile, matching: find.text('今天的安排')),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(c.homeOrder, defaultHomeOrder);
    expect(await StorageService.loadHomeOrder(), defaultHomeOrder);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    g.dispose();
  });
  testWidgets('home visibility saves and timetable retains metadata action', (
    tester,
  ) async {
    final c = CampusController();
    final g = GuideController();
    await tester.pumpWidget(
      MaterialApp(
        home: MainScaffold(controller: c, guideController: g),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('旧版兼容登录'), findsNothing);
    c.demo();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('首页管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('今天的安排'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(await StorageService.hiddenModules(), {HomeModule.arrangements});
    expect(
      find.byKey(const ValueKey('home-module-arrangements')),
      findsNothing,
    );
    await tester.tap(find.byIcon(NavSymbols.timetable));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('补充考核方式与学分'), findsOneWidget);
    expect(find.text('学期课程清单'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    g.dispose();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shishan_campus/services/official_library.dart';
import 'package:shishan_campus/services/official_clubs.dart';

import 'support/official_directory_fixtures.dart';

import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/views/library_screen.dart';
import 'package:shishan_campus/views/clubs_screen.dart';
import 'package:shishan_campus/theme/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets('club list restores clicked position after detail back', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = CampusController();
    final source = OfficialClubs(client: MockClient((_) async => roster(70)));
    await tester.pumpWidget(
      MaterialApp(
        home: ClubsScreen(controller: c, directory: source),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    final target = find.byType(ListTile).at(2);
    final name = tester
        .widget<Text>(
          find.descendant(of: target, matching: find.byType(Text)).first,
        )
        .data!;
    final before = tester.getTopLeft(target).dy;
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.text('社团详情'), findsOneWidget);
    await tester.tap(find.byTooltip('返回社团列表'));
    await tester.pumpAndSettle();
    final restored = find.widgetWithText(ListTile, name);
    expect(restored, findsOneWidget);
    expect(tester.getTopLeft(restored).dy, closeTo(before, 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'library search, pagination, detail and return at $width with large text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final requests = <http.Request>[];
        final c = CampusController();
        final source = OfficialLibrary(
          client: MockClient((request) async {
            requests.add(request);
            return switch (request.url.queryParameters['func']) {
              'find-b' => cataloguePage(1, ['1', '2'], more: true),
              'short-jump' => cataloguePage(2, ['2', '3']),
              'full-set-set' => bookDetail(),
              'item-global' => holdings(),
              _ => http.Response('unexpected request', 400),
            };
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: LibraryScreen(controller: c, directory: source),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '植物');
        await tester.tap(find.text('检索图书'));
        await tester.pumpAndSettle();
        expect(requests.first.url.queryParameters['find_code'], 'WRD');
        await tester.ensureVisible(find.text('加载下一页'));
        await tester.tap(find.text('加载下一页'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('已显示全部查询结果'));
        expect(
          requests
              .where((r) => r.url.queryParameters['func'] == 'short-jump')
              .length,
          1,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, 800));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('图书1'));
        await tester.tap(find.text('图书1'));
        await tester.pumpAndSettle();
        expect(find.text('图书1详情'), findsOneWidget);
        await tester.ensureVisible(find.text('已借出'));
        expect(find.text('已借出'), findsOneWidget);
        expect(find.text('图书简介 & 内容'), findsOneWidget);
        if (width < 840) {
          await tester.tap(find.byTooltip('返回图书列表'));
          await tester.pumpAndSettle();
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, 1500));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), '不存在');
        await tester.pumpAndSettle();
        expect(find.text('图书1详情'), findsNothing);
        expect(find.text('图书1'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
    testWidgets(
      'official clubs filter, roster retry and published detail at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var fail = true;
        final c = CampusController();
        final source = OfficialClubs(
          client: MockClient((_) async {
            if (fail) {
              fail = false;
              return http.Response('error', 503);
            }
            return roster(2);
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: ClubsScreen(controller: c, directory: source),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('校团委社团公示暂时无法读取'), findsOneWidget);
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '读书社1');
        await tester.pumpAndSettle();
        expect(find.text('读书社2'), findsNothing);
        await tester.tap(find.widgetWithText(ListTile, '读书社1'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('2025 年度 · A 级'));
        expect(find.text('查看校团委公示'), findsOneWidget);
        if (width < 840) {
          await tester.tap(find.byTooltip('返回社团列表'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), '无匹配');
        await tester.pumpAndSettle();
        expect(find.text('没有找到社团'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
}

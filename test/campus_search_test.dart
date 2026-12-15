import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/controllers/campus_search_controller.dart';
import 'package:shishan_campus/models/guide_catalog.dart';
import 'package:shishan_campus/models/official_services.dart';
import 'package:shishan_campus/services/official_web.dart';
import 'package:shishan_campus/services/official_store.dart';
import 'package:shishan_campus/views/campus_search_screen.dart';
import 'package:shishan_campus/views/service_catalog_view.dart';
import 'package:shishan_campus/views/guide_screen.dart';
import 'package:shishan_campus/views/official_service_screen.dart';

const item = OfficialItem(
  title: '补考安排',
  url: 'https://bksy.hzau.edu.cn/info/1006/123.htm',
  feed: OfficialFeed.notices,
);

class FakeWeb extends OfficialWeb {
  bool fail = false;
  Completer<OfficialPage>? pending;
  @override
  Future<OfficialPage> list(OfficialFeed feed, {String? next}) async {
    if (pending != null) return pending!.future;
    if (fail) throw StateError('offline');
    if (feed != OfficialFeed.notices) return const OfficialPage([], null);
    return OfficialPage([
      item,
      if (next != null)
        const OfficialItem(
          title: '新通知',
          url: 'https://bksy.hzau.edu.cn/info/1006/124.htm',
          feed: OfficialFeed.notices,
        ),
    ], next == null ? 'https://bksy.hzau.edu.cn/jgsz/tzgg/1.htm' : null);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('search loads cache and bookmarks, deduplicates pagination and retains offline results', () async {
    final store = OfficialStore(), web = FakeWeb();
    await store.save(OfficialFeed.notices, const OfficialPage([item], null));
    await store.saveBookmarks([item]);
    final c = CampusSearchController(store: store, web: web);
    await c.init();
    expect(c.items.length, 1);
    await c.refresh();
    expect(c.items.length, 1);
    await c.refresh(more: OfficialFeed.notices);
    expect(c.items.length, 2);
    web.fail = true;
    await c.refresh();
    expect(c.items.length, 2);
    expect(c.errors.length, 3);
    expect(c.busy, false);
    c.dispose();
  });
  test('disposing an in-flight search does not publish results', () async {
    final web = FakeWeb()..pending = Completer<OfficialPage>();
    final c = CampusSearchController(web: web);
    var changes = 0;
    c.addListener(() => changes++);
    final request = c.refresh();
    c.dispose();
    final before = changes;
    web.pending!.complete(const OfficialPage([item], null));
    await request;
    expect(changes, before);
    expect(c.pages, isEmpty);
  });
  test('natural-language aliases reach the appropriate guide', () {
    expect(
      guideTopics.where((t) => t.matches('校园卡丢了')).single.title,
      '校园卡使用与补办',
    );
    expect(guideTopics.where((t) => t.matches('宿舍没电')).single.title, '宿舍用电与报修');
    expect(searchMatches('校园卡 补办', '校园卡 补办'), true);
  });
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'unified search at $width supports aliases, clear, scopes and cached notices',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await OfficialStore().save(
          OfficialFeed.notices,
          const OfficialPage([item], null),
        );
        final campus = CampusController()..demo(),
            guides = GuideController(),
            data = CampusSearchController(web: FakeWeb());
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: CampusSearchScreen(
              campus: campus,
              guides: guides,
              controller: data,
              actions: ServiceActions(
                onOpenScores: () {},
                onOpenExams: () {},
                onOpenGuides: () {},
                onOpenCatalog: () {},
              ),
              onReadGuide: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(SearchBar), '宿舍没电');
        await tester.pumpAndSettle();
        expect(find.text('宿舍电量'), findsOneWidget);
        await tester.tap(find.widgetWithText(ChoiceChip, '攻略'));
        await tester.pumpAndSettle();
        expect(find.text('宿舍用电与报修'), findsOneWidget);
        await tester.tap(find.text('宿舍用电与报修'));
        await tester.pumpAndSettle();
        expect(find.byType(OfficialServiceScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(SearchBar), '补考');
        await tester.tap(find.widgetWithText(ChoiceChip, '官方内容'));
        await tester.pumpAndSettle();
        expect(find.text('补考安排'), findsOneWidget);
        await tester.tap(find.byTooltip('清除搜索'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        campus.dispose();
        guides.dispose();
        data.dispose();
      },
    );
    testWidgets(
      'integrated guides keep official instructions accessible offline at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final guides = GuideController();
        await tester.pumpWidget(
          MaterialApp(
            home: ListenableBuilder(
              listenable: guides,
              builder: (context, _) =>
                  Scaffold(body: GuideScreen(controller: guides, isDemo: true)),
            ),
          ),
        );
        await tester.tap(find.text('学习办事'));
        await tester.pumpAndSettle();
        expect(find.text('学务办理指南'), findsOneWidget);
        expect(find.text('办事部门与联系方式'), findsOneWidget);
        await tester.enterText(find.byType(SearchBar), '不存在');
        await tester.pumpAndSettle();
        expect(find.textContaining('没有匹配的攻略'), findsOneWidget);
        await tester.tap(find.byTooltip('清除搜索'));
        await tester.pumpAndSettle();
        expect(find.text('学务办理指南'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        guides.dispose();
      },
    );
  }
}

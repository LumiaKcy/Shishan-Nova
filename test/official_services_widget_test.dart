import 'package:flutter/material.dart';
import 'package:shishan_campus/views/campus_bus_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/models/official_services.dart';
import 'package:shishan_campus/services/official_web.dart';
import 'package:shishan_campus/controllers/official_controller.dart';
import 'package:shishan_campus/views/official_feed_screen.dart';
import 'package:shishan_campus/views/service_catalog_view.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/service_catalog.dart';
import 'package:shishan_campus/models/guide_catalog.dart';
import 'package:shishan_campus/views/guide_topics.dart';
import 'package:shishan_campus/views/official_service_screen.dart';
import 'package:shishan_campus/views/service_components.dart';
import 'package:shishan_campus/theme/theme.dart';

class PageWeb extends OfficialWeb {
  @override
  Future<OfficialPage> list(OfficialFeed feed, {String? next}) async =>
      OfficialPage([
        for (var i = 1; i <= 20; i++)
          OfficialItem(
            title: '${feed.label}第$i条',
            url: 'https://bksy.hzau.edu.cn/info/1006/$i.htm',
            feed: feed,
            published: '2026-11-11',
          ),
      ], null);
  @override
  Future<OfficialArticle> article(String url) async =>
      const OfficialArticle('这是官方正文的测试内容。', [], {});
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('search result opens the requested official article directly', (
    tester,
  ) async {
    final controller = OfficialController(web: PageWeb());
    const target = OfficialItem(
      title: '搜索命中的文章',
      url: 'https://bksy.hzau.edu.cn/info/1006/999.htm',
      feed: OfficialFeed.guides,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OfficialFeedScreen(
          controller: controller,
          initialFeed: OfficialFeed.guides,
          initialItem: target,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.selected?.url, target.url);
    expect(find.text('这是官方正文的测试内容。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'official feed detail, bookmarks and independent columns at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = OfficialController(web: PageWeb());
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: OfficialFeedScreen(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('教学通知第1条'));
        await tester.tap(find.text('教学通知第1条'));
        await tester.pumpAndSettle();
        expect(find.text('这是官方正文的测试内容。'), findsOneWidget);
        await tester.tap(find.text('收藏'));
        await tester.pumpAndSettle();
        expect(controller.saved.length, 1);
        if (width < 840) {
          await tester.tap(find.byTooltip('返回列表'));
          await tester.pumpAndSettle();
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('仅看收藏'));
        await tester.tap(find.text('仅看收藏'));
        await tester.pumpAndSettle();
        expect(find.text('教学通知第1条'), findsOneWidget);
        expect(find.text('教学通知第2条'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
    testWidgets(
      'live bus link and honest official-service screens fit at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Widget page(Widget child) => MaterialApp(
          theme: AppTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: child,
          ),
        );
        final campus = CampusController();
        addTearDown(campus.dispose);
        final bus = normalizeHomeServices(['bus']).single;
        expect(bus.matches('校园交通'), isTrue);
        final topic = guideTopics.singleWhere((t) => t.service == bus);
        final actions = ServiceActions(
          onOpenScores: () {},
          onOpenExams: () {},
          onOpenGuides: () {},
          onOpenCatalog: () {},
        );
        await tester.pumpWidget(
          page(
            Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    TextButton(
                      onPressed: serviceAction(context, campus, actions, bus),
                      child: Text(bus.title),
                    ),
                    TextButton(
                      onPressed: () => openGuideTopic(context, topic),
                      child: Text(topic.title),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final label in ['实时校巴', '实时校巴地图']) {
          await tester.tap(find.text(label));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.byType(CampusBusScreen), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
        await tester.pump(const Duration(seconds: 11));
        for (final kind in OfficialServiceKind.values) {
          await tester.pumpWidget(page(OfficialServiceScreen(kind: kind)));
          await tester.pumpAndSettle();
          expect(find.byType(ServiceField), findsWidgets);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}

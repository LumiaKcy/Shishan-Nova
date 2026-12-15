import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/campus_card.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/campus_card_screen.dart';
import 'package:shishan_campus/views/campus_services_screen.dart';

import 'package:shishan_campus/models/service_catalog.dart';
import 'package:shishan_campus/models/guide_catalog.dart';
import 'package:shishan_campus/views/guide_topics.dart';

void main() {
  test('old card shortcuts migrate to a single guide', () {
    expect(normalizeHomeServices(['card', 'power']), [
      ServiceEntry.campusGuides,
      ServiceEntry.power,
    ]);
    expect(normalizeHomeServices(['card', 'power', 'campusGuides']), [
      ServiceEntry.power,
      ServiceEntry.campusGuides,
    ]);
    expect(guideOnlyServices, contains(ServiceEntry.card));
    expect(defaultHomeServices, isNot(contains(ServiceEntry.card)));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('campus card model logic', () {
    test(
      'evaluateCardTimeStatus handles boundary service windows and meals',
      () {
        final beforeOpen = evaluateCardTimeStatus(
          DateTime(2026, 11, 13, 1, 29),
        );
        expect(beforeOpen.isOnline, isFalse);
        expect(beforeOpen.mealLabel, contains('早餐'));

        final atOpen = evaluateCardTimeStatus(DateTime(2026, 11, 13, 1, 30));
        expect(atOpen.isOnline, isTrue);
        expect(atOpen.mealLabel, contains('早餐'));

        final noon = evaluateCardTimeStatus(DateTime(2026, 11, 13, 12, 15));
        expect(noon.isOnline, isTrue);
        expect(noon.mealLabel, contains('午餐'));

        final dinner = evaluateCardTimeStatus(DateTime(2026, 11, 13, 18, 0));
        expect(dinner.isOnline, isTrue);
        expect(dinner.mealLabel, contains('晚餐'));

        final lastOnlineMinute = evaluateCardTimeStatus(
          DateTime(2026, 11, 13, 22, 59),
        );
        expect(lastOnlineMinute.isOnline, isTrue);
        expect(lastOnlineMinute.mealLabel, contains('夜宵'));

        final nightCutoff = evaluateCardTimeStatus(
          DateTime(2026, 11, 13, 23, 0),
        );
        expect(nightCutoff.isOnline, isFalse);
        expect(nightCutoff.mealLabel, contains('夜宵'));
      },
    );

    test('terminal points and trouble items cover verified 2026 rules', () {
      expect(
        campusCardPoints
            .where((p) => p.category == CardPointCategory.reissuance)
            .length,
        3,
      );
      expect(
        campusCardPoints
            .where((p) => p.category == CardPointCategory.cash)
            .length,
        2,
      );
      expect(
        campusCardPoints
            .where((p) => p.category == CardPointCategory.kiosk)
            .length,
        7,
      );
      expect(
        campusCardPoints
            .where((p) => p.matches('桃园', CardPointCategory.reissuance))
            .single
            .name,
        contains('桃园食堂 1 楼'),
      );
      expect(
        campusCardTroubles
            .where((t) => t.matches('brla', CardTroubleTopic.waterControl))
            .single
            .solution,
        contains('5 元'),
      );
      expect(
        campusCardTroubles
            .where((t) => t.matches('越权', CardTroubleTopic.alipay))
            .single
            .title,
        contains('慧新云校'),
      );
      expect(
        campusCardTroubles
            .where((t) => t.matches('500', CardTroubleTopic.security))
            .single
            .solution,
        contains('30 元'),
      );
    });
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'CampusCardScreen flows work without overflow at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        const channel = MethodChannel('dev.shishan.campus/official_links');
        final calls = <(String, Map<String, dynamic>)>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            calls.add((
              call.method,
              Map<String, dynamic>.from(call.arguments as Map),
            ));
            return true;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: width > 1000 ? AppTheme.dark() : AppTheme.light(),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width < 600 ? 1.6 : 1.0),
                ),
                child: CampusCardScreen(
                  now: () => DateTime(2026, 11, 13, 12, 0),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('校园卡服务中心'), findsOneWidget);
        expect(find.text('线上服务时段 01:30–23:00'), findsOneWidget);
        expect(find.text('午餐时段 10:00–15:59'), findsOneWidget);

        final openPortalBtn = find.text('打开信息门户');
        await tester.ensureVisible(openPortalBtn);
        await tester.pumpAndSettle();
        await tester.tap(openPortalBtn);
        await tester.pumpAndSettle();
        expect(calls.last.$1, 'open');
        expect(calls.last.$2, {'url': campusCardPortalUrl});

        final copyBtn = find.text('复制「慧新云校」');
        await tester.ensureVisible(copyBtn);
        await tester.pumpAndSettle();
        await tester.tap(copyBtn);
        await tester.pumpAndSettle();
        expect(copied, campusCardAlipayApplet);
        expect(find.text('已复制支付宝小程序名「慧新云校」'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        final urgentLostBtn = find.text('24h 紧急挂失');
        await tester.ensureVisible(urgentLostBtn);
        await tester.pumpAndSettle();
        await tester.tap(urgentLostBtn);
        await tester.pumpAndSettle();
        expect(find.text('24 小时及官方服务热线'), findsOneWidget);

        final dialBtn = find.text('拨打 027-87671141');
        await tester.ensureVisible(dialBtn);
        await tester.pumpAndSettle();
        await tester.tap(dialBtn);
        await tester.pumpAndSettle();
        expect(calls.last.$1, 'dial');
        expect(calls.last.$2, {'phone': '027-87671141'});

        final reissuanceJump = find.text('查看 3 处补卡一体机位置');
        await tester.ensureVisible(reissuanceJump);
        await tester.pumpAndSettle();
        await tester.tap(reissuanceJump);
        await tester.pumpAndSettle();
        expect(find.text('匹配网点与终端'), findsOneWidget);
        expect(find.text('3 处'), findsOneWidget);

        final pointSearchBar = find.byType(SearchBar);
        await tester.ensureVisible(pointSearchBar);
        await tester.pumpAndSettle();
        await tester.enterText(pointSearchBar, '不存在的机房');
        await tester.pumpAndSettle();
        expect(find.text('没有匹配的校园卡网点'), findsOneWidget);

        final clearPointBtn = find.byTooltip('清除地点搜索');
        await tester.ensureVisible(clearPointBtn);
        await tester.pumpAndSettle();
        await tester.tap(clearPointBtn);
        await tester.pumpAndSettle();
        expect(find.text('桃园食堂 1 楼（圈存补卡一体机）'), findsOneWidget);

        final troubleTab = find.text('排查与密码');
        await tester.ensureVisible(troubleTab);
        await tester.pumpAndSettle();
        await tester.tap(troubleTab);
        await tester.pumpAndSettle();

        final troubleSearchBar = find.byType(SearchBar);
        await tester.ensureVisible(troubleSearchBar);
        await tester.pumpAndSettle();
        await tester.enterText(troubleSearchBar, 'Loc');
        await tester.pumpAndSettle();
        expect(find.text('控水器显示 Loc'), findsOneWidget);
        expect(find.text('控水器显示 brla'), findsNothing);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'CampusCardScreen shows overnight notice at 23:30 and opens only from guides',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CampusCardScreen(now: () => DateTime(2026, 11, 13, 23, 30)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('夜间维护时段 23:00–01:30'), findsOneWidget);

      final controller = CampusController();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CampusServicesScreen(
            controller: controller,
            onOpenScores: () {},
            onOpenExams: () {},
            onOpenGuides: () {},
            onOpenCatalog: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('校园卡'), findsNothing);
      openGuideTopic(
        tester.element(find.byType(CampusServicesScreen)),
        guideTopics.singleWhere((t) => t.service == ServiceEntry.card),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CampusCardScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}

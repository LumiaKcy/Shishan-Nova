import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';

import 'package:shishan_campus/views/free_room_screen.dart';
import 'package:shishan_campus/views/rub_screen.dart';
import 'package:shishan_campus/views/power_screen.dart';
import 'package:shishan_campus/views/southlake_screen.dart';
import 'package:shishan_campus/theme/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  for (final width in [360.0, 1280.0]) {
    for (final service in ['free', 'rub', 'power', 'run']) {
      testWidgets(
        '$service service demo flow at width $width, large text on phone',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 1000);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final c = CampusController();

          Widget page() => switch (service) {
            'free' => FreeRoomScreen(controller: c),
            'rub' => RubScreen(controller: c),
            'power' => PowerScreen(controller: c),
            _ => SouthLakeScreen(controller: c),
          };
          await tester.pumpWidget(
            MaterialApp(
              theme: width > 1000 ? AppTheme.dark() : AppTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width < 600 ? 1.6 : 1),
                ),
                child: child!,
              ),
              home: ListenableBuilder(
                listenable: c,
                builder: (context, _) => page(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          c.demo();
          await tester.pumpAndSettle();
          if (service == 'free') {
            await tester.ensureVisible(find.text('查询空教室'));
            await tester.tap(find.text('查询空教室'));
            await tester.pumpAndSettle();
            expect(find.text('101'), findsOneWidget);
            expect(find.text('102'), findsOneWidget);
            await tester.ensureVisible(find.text('只看所选时段均空闲的教室'));
            await tester.tap(find.byType(SwitchListTile));
            await tester.pumpAndSettle();
            expect(find.text('102'), findsOneWidget);
            expect(find.text('101'), findsNothing);
            await tester.scrollUntilVisible(
              find.text('教学楼'),
              -300,
              scrollable: find.byType(Scrollable).first,
            );
            final selector = find.byType(DropdownButtonFormField<String>).first;
            // 居中露出，避免停在顶栏边缘点不到。
            await Scrollable.ensureVisible(
              tester.element(selector),
              alignment: .5,
            );
            await tester.pumpAndSettle();
            await tester.tap(selector);
            await tester.pumpAndSettle();
            await tester.tap(find.text('二教').last);
            await tester.pumpAndSettle();
            expect(find.text('102'), findsNothing);
          } else if (service == 'rub') {
            await tester.enterText(find.byType(TextField), '植物');
            await tester.tap(find.widgetWithText(FilledButton, '搜索课程'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('植物学（示例）').first);
            await tester.pumpAndSettle();
            expect(find.text('周二 · 第 3–4 节'), findsOneWidget);
            if (width < 600) {
              await tester.tap(find.byTooltip('返回课程搜索'));
              await tester.pumpAndSettle();
              expect(find.widgetWithText(FilledButton, '搜索课程'), findsOneWidget);
            }
          } else if (service == 'power') {
            expect(find.text('¥ 23.45'), findsOneWidget);
            expect(find.text('今日零点余额（元）'), findsOneWidget);
            expect(find.text('获取寝室列表'), findsNothing);
            await tester.tap(find.byTooltip('刷新余额'));
            await tester.pumpAndSettle();
            expect(find.text('博园 101（示例）'), findsOneWidget);
          } else {
            await tester.tap(find.text('查询南湖跑记录'));
            await tester.pumpAndSettle();
            await tester.ensureVisible(find.text('42'));
            expect(find.text('42'), findsOneWidget);
            expect(find.text('60'), findsOneWidget);
            final selector = find.byType(DropdownButtonFormField<String>);
            await tester.ensureVisible(selector);
            await tester.tap(selector);
            await tester.pumpAndSettle();
            await tester.tap(find.text('2025–2026 · 第 2 学期').last);
            await tester.pumpAndSettle();
            expect(find.text('42'), findsNothing);
            expect(find.text('60'), findsOneWidget);
          }

          expect(tester.takeException(), null);
          await tester.pumpWidget(const SizedBox());
          c.dispose();
        },
      );
    }
  }
}

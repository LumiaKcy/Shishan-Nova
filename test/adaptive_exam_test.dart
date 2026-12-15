import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/views/navigation_icon.dart';
import 'package:shishan_campus/views/campus_nav_bar.dart';
import 'package:shishan_campus/views/main_scaffold.dart';
import 'package:shishan_campus/views/exam_screen.dart';
import 'package:shishan_campus/views/campus_services_screen.dart';
import 'package:shishan_campus/models/exams.dart';
import 'package:shishan_campus/theme/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  for (final size in [
    const Size(390, 844),
    const Size(600, 960),
    const Size(840, 1000),
    const Size(1280, 800),
  ]) {
    testWidgets(
      'navigation adapts to $size and preserves selected tab across resize',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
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
        expect(
          find.byType(NavigationRail),
          size.width >= 600 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(CampusNavBar),
          size.width < 600 ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.byTooltip('我的'));
        await tester.pumpAndSettle();
        expect(find.text('首页管理'), findsOneWidget);
        expect(find.text('全部校园服务'), findsNothing);
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(find.text('账号与隐私'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byTooltip('我的'), findsOneWidget);
        expect(find.text('本机使用'), findsNothing);
        expect(find.byType(CampusNavBar), findsOneWidget);
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        g.dispose();
      },
    );
  }
  for (final wide in [false, true]) {
    testWidgets(
      'exam ${wide ? "two-pane" : "phone"} query, details, scope and screenshot',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = wide
            ? const Size(1280, 800)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = CampusController();
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: AppTheme.light(),
              home: ExamScreen(controller: c),
            ),
          ),
        );
        await tester.pumpAndSettle();
        c.demo();
        await tester.pumpAndSettle();
        expect(find.byType(ExamDetails), wide ? findsOneWidget : findsNothing);
        await tester.tap(find.text('植物学（示例）').first);
        await tester.pumpAndSettle();
        expect(find.byType(ExamDetails), findsOneWidget);
        expect(find.text('座位号'), findsOneWidget);
        expect(find.text('18'), findsOneWidget);
        if (!wide) {
          await tester.tap(find.byTooltip('返回考试列表'));
          await tester.pumpAndSettle();
        }
        if (wide) {
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            Directory('build/screenshots').createSync(recursive: true);
            File('build/screenshots/exams-pad.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        if (wide) {
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(find.byType(ExamDetails), findsOneWidget);
          await tester.tap(find.byTooltip('返回考试列表'));
          await tester.pumpAndSettle();
        }
        c.selectExamScope(const ExamScope(2025, 2));
        await tester.pumpAndSettle();
        expect(find.text('植物学（示例）'), findsNothing);
        await tester.tap(find.text('查询考试'));
        await tester.pumpAndSettle();
        expect(find.text('植物学（示例）'), findsWidgets);
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  testWidgets(
    'large text on phone keeps main screens and exam controls within bounds',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = CampusController();
      final g = GuideController();
      Widget app(Widget home) => MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: home,
      );
      await tester.pumpWidget(
        app(MainScaffold(controller: c, guideController: g)),
      );
      await tester.pumpAndSettle();
      c.demo();
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.tap(find.byIcon(NavSymbols.academics));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.tap(find.byTooltip('我的'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.pumpWidget(app(ExamScreen(controller: c)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      g.dispose();
    },
  );
  testWidgets('campus services wrap at large text and narrow width', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = CampusController();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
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
    expect(find.text('考试'), findsNothing);
    expect(find.text('空教室'), findsOneWidget);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}

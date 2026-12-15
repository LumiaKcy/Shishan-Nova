import 'package:shishan_campus/views/navigation_icon.dart';

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/campus_nav_bar.dart';
import 'package:shishan_campus/views/glass_nav_bar.dart';
import 'package:shishan_campus/views/main_scaffold.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<(CampusController, GuideController)> pump(
    WidgetTester tester,
    Size size,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = CampusController();
    final g = GuideController();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: c,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.light(),
          home: MainScaffold(controller: c, guideController: g),
        ),
      ),
    );
    await tester.pumpAndSettle();
    c.demo();
    await tester.pumpAndSettle();
    expect(find.byTooltip('我的'), findsOneWidget);
    await tester.pumpAndSettle();
    return (c, g);
  }

  for (final glass in [false, true]) {
    testWidgets(
      'tab icons transition and settle after rapid taps, glass=$glass',
      (tester) async {
        final (c, g) = await pump(tester, const Size(390, 844));
        if (glass) {
          await c.toggleGlassNavBar(true);
          await tester.pumpAndSettle();
        }
        var clicks = 0;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.selectionClick') {
            clicks++;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        final bar = find.byType(glass ? GlassNavBar : CampusNavBar);
        Finder tab(IconData icon) =>
            find.descendant(of: bar, matching: find.byIcon(icon));
        double fill(IconData icon) => tester.widget<Icon>(tab(icon)).fill!;
        await tester.tap(tab(NavSymbols.academics));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        // 描边到实心是连续过渡，不是两张图标互换。
        expect(fill(NavSymbols.academics), inExclusiveRange(0, 1));
        expect(fill(NavSymbols.today), inExclusiveRange(0, 1));
        await tester.tap(tab(NavSymbols.timetable));
        await tester.pumpAndSettle();
        expect(fill(NavSymbols.academics), 0);
        expect(fill(NavSymbols.today), 0);
        expect(fill(NavSymbols.timetable), 1);
        expect(clicks, 2);
        await tester.tap(tab(NavSymbols.timetable));
        await tester.pumpAndSettle();
        expect(clicks, 2);
        if (glass) {
          await tester.drag(tab(NavSymbols.timetable), const Offset(80, 0));
          await tester.pumpAndSettle();
          expect(clicks, 3);
        }
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        g.dispose();
      },
    );
  }
  testWidgets('phone bar: 64dp tall, icon only, labelled for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final (c, g) = await pump(tester, const Size(390, 844));
    final bar = find.byType(CampusNavBar);
    expect(tester.getSize(bar), const Size(390, 64));
    expect(find.descendant(of: bar, matching: find.byType(Text)), findsNothing);
    for (final (label, selected) in [('今天', true), ('课表', false)]) {
      expect(
        tester.getSemantics(
          find.descendant(of: bar, matching: find.byTooltip(label)),
        ),
        isSemantics(
          label: label,
          isButton: true,
          hasSelectedState: true,
          isSelected: selected,
          hasTapAction: true,
        ),
      );
    }
    final pills = find.descendant(
      of: bar,
      matching: find.byType(AnimatedContainer),
    );
    for (var i = 0; i < 3; i++) {
      expect(tester.getSize(pills.at(i)), const Size(64, 36));
    }
    // 整个三分之一宽度都能点，不限于胶囊。
    await tester.tapAt(tester.getRect(bar).bottomRight - const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(tester.widget<CampusNavBar>(bar).selectedIndex, 2);

    // 按下立即缩小，松手回弹时略微超过原大小。
    double scale() => tester
        .widget<ScaleTransition>(
          find
              .descendant(of: bar, matching: find.byType(ScaleTransition))
              .first,
        )
        .scale
        .value;
    final press = await tester.startGesture(tester.getCenter(pills.first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(scale(), closeTo(.92, .001));
    await press.up();
    await tester.pump();
    var peak = 0.0;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (scale() > peak) peak = scale();
    }
    expect(peak, greaterThan(1));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(tester.widget<CampusNavBar>(bar).selectedIndex, 0);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    g.dispose();
  });

  testWidgets('reduced motion fills the glyph immediately', (tester) async {
    Future<void> show(bool selected) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: NavigationIcon(
            icon: NavSymbols.academics,
            selected: selected,
            color: Colors.black,
            selectedColor: Colors.white,
          ),
        ),
      ),
    );
    await show(false);
    await show(true);
    await tester.pump();
    final icon = tester.widget<Icon>(find.byIcon(NavSymbols.academics));
    expect(icon.fill, 1);
    expect(icon.color, Colors.white);
  });

  testWidgets('phone: switch turns the bottom bar into glass and persists', (
    tester,
  ) async {
    final (c, g) = await pump(tester, const Size(390, 844));
    expect(find.byType(BackdropFilter), findsNothing);

    await tester.tap(find.byTooltip('我的'));
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(SwitchListTile, '底栏液态玻璃');
    await tester.scrollUntilVisible(toggle, 200);
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(c.glassNavBarEnabled, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool('campus_glass_nav_bar'),
      isTrue,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter.filter, isA<ImageFilter>());
    expect(find.byType(CampusNavBar), findsNothing);
    final bar = find.byType(GlassNavBar);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).extendBody,
      isTrue,
    );

    // 三个标签按手机可用宽度收窄，胶囊仍为 64dp 高、距底 12dp。
    final glass = tester.getRect(
      find.descendant(of: bar, matching: find.byType(ClipRRect)),
    );
    expect(glass.size, const Size(224, 64));
    expect(glass.center.dx, 195);
    expect(glass.bottom, 844 - 12);

    // 点标签切换页面。
    await tester.tap(find.descendant(of: bar, matching: find.text('学业')));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassNavBar>(bar).selectedIndex, 2);

    // 在底栏上横向拖动，药丸跟手，松手后选中最近的标签。
    await tester.drag(
      find.descendant(of: bar, matching: find.text('学业')),
      const Offset(-80, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<GlassNavBar>(bar).selectedIndex, 1);
    expect(tester.widget<GlassNavBar>(bar).tabs.length, 3);
    await tester.tap(find.byTooltip('我的'));
    await tester.pumpAndSettle();
    expect(find.text('账号与隐私'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<GlassNavBar>(bar).selectedIndex, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    g.dispose();
  });

  testWidgets('tablet: option is hidden and no glass bar is built', (
    tester,
  ) async {
    final (c, g) = await pump(tester, const Size(1280, 800));
    await c.toggleGlassNavBar(true);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('我的'));
    await tester.pumpAndSettle();
    expect(find.text('壁纸取色（动态色彩）', skipOffstage: false), findsOneWidget);
    expect(find.text('底栏液态玻璃', skipOffstage: false), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    g.dispose();
  });
}

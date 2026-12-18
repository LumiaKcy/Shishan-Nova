import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shishan_campus/views/campus_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shishan_campus/views/campus_bus_screen.dart';
import 'package:shishan_campus/views/components.dart';
import 'package:shishan_campus/services/live_bus.dart';

void main() {
  test('arrival requires recent movement toward selected stop', () {
    const line = BusLine('1', '1号线', [
      BusPoint('A', 0, 0, null),
      BusPoint('B', 500, 0, null),
      BusPoint('C', 1000, 0, null),
    ]);
    final now = DateTime.utc(2026);
    BusPoint car(double angle, double speed, int age) => BusPoint(
      'A1',
      250,
      0,
      now.subtract(Duration(seconds: age)),
      speed: speed,
      heading: angle,
    );
    final candidates = [
      car(90, 18, 0),
      car(270, 16, 0),
      car(90, 0, 0),
      car(0, 20, 0),
      car(90, 16, 80),
    ];
    final east = line.arrivals(2, candidates, now).single;
    expect(east.toward, 'C');
    expect(east.minutes, 4);
    expect(line.arrivals(0, candidates, now).single.toward, 'A');
  });

  test('station distances and China local timestamps', () {
    final p = BusPoint.read({
      'mlng': 114.34,
      'mlat': 30.48,
      'vi': '001',
      'tm': '2026-12-14T12:00:00',
    }, vehicle: true)!;
    expect(p.fresh(DateTime.utc(2026, 12, 14, 4, 1)), isTrue);
    expect(p.fresh(DateTime.utc(2026, 12, 14, 4, 3)), isFalse);
    expect(
      BusPoint.read({'mlng': 0, 'mlat': 0, 'vi': '001'}, vehicle: true),
      isNull,
    );
  });
  testWidgets('offline first launch draws bundled geography and routes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = MockClient((_) async => http.Response('', 503));
    await tester.runAsync(() async {
      await CampusLayer.source;
    });
    await tester.pumpWidget(MaterialApp(home: CampusBusScreen(client: client)));
    await tester.pumpAndSettle();
    expect(find.text('校巴数据更新失败'), findsOneWidget);
    expect(find.text('3号线'), findsOneWidget);
    expect(find.text('等待定位恢复'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CampusLayer),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    await tester.drag(
      find.byType(CampusLayer),
      const Offset(45, 0),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全线视图'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    client.close();
  });
  testWidgets('native bus refresh, route selection, pause and stale fallback', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    final client = MockClient((r) async {
      expect(r.url.host, 'car.hzau.edu.cn');
      if (r.method == 'GET') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'code': 200,
              'data': [
                for (final id in [1, 2, 3])
                  {
                    'routeId': id,
                    'routeName': '$id号线',
                    'routeStationVOS': [
                      {
                        'stationName': '西门',
                        'longitude': 114.34,
                        'latitude': 30.48,
                      },
                      {
                        'stationName': '东门',
                        'longitude': 114.35,
                        'latitude': 30.48,
                      },
                    ],
                  },
              ],
            }),
          ),
          200,
        );
      }
      calls++;
      if (calls > 1) return http.Response('', 503);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'data': [
              {
                'routeId': 1,
                'positions': [
                  {
                    'vi': '001',
                    'mlng': 114.3401,
                    'mlat': 30.48,
                    'tm': DateTime.now().toUtc().toIso8601String(),
                  },
                ],
              },
            ],
          }),
        ),
        200,
      );
    });
    await tester.pumpWidget(MaterialApp(home: CampusBusScreen(client: client)));
    await tester.pumpAndSettle();
    expect(find.text('001 · 西门附近'), findsOneWidget);
    // 绿色到站卡里的每行文字都用与底色配套的浅色。
    final card = find.ancestor(
      of: find.text('预计到站 · 本机估算'),
      matching: find.byType(HeroCard),
    );
    final scheme = Theme.of(tester.element(card)).colorScheme;
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: card, matching: find.byType(RichText)),
    )) {
      // 右下角的淡色图标只是衬底，不算文字。
      if (text.text.style?.fontFamily == 'MaterialIcons') continue;
      expect(text.text.style?.color, scheme.onPrimaryContainer);
    }
    expect(find.text('站点图'), findsOneWidget);
    expect(find.byTooltip('全线视图'), findsOneWidget);
    await tester.tap(find.text('站点图'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('全线视图'), findsNothing);
    expect(find.text('001 · 10 米'), findsOneWidget);
    await tester.tap(find.text('离线地图'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('全线视图'), findsOneWidget);
    await tester.tap(find.text('3号线'));
    await tester.pumpAndSettle();
    expect(find.text('当前线路暂无车辆定位'), findsOneWidget);
    await tester.tap(find.text('1号线'));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 6));
    expect(calls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('校巴数据更新失败'), findsOneWidget);
    expect(find.textContaining('历史记录'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    client.close();
  });
}

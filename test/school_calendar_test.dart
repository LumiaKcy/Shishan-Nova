import 'package:shishan_campus/models/models.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shishan_campus/services/school_calendar.dart';
import 'package:shishan_campus/views/school_calendar_screen.dart';
import 'package:shishan_campus/views/components.dart';

class MemoryCalendarStore extends SchoolCalendarStore {
  final Uint8List bytes;
  MemoryCalendarStore(this.bytes);
  @override
  Future<(Uint8List, DateTime)> load(SchoolCalendarImage image) async =>
      (bytes, DateTime(2026, 11, 10));
  @override
  Future<(Uint8List, DateTime)> refresh(SchoolCalendarImage image) async =>
      throw const HttpException('offline');
}

class _OfflineCalendarStore extends SchoolCalendarStore {
  @override
  Future<(Uint8List, DateTime)> load(SchoolCalendarImage image) async =>
      throw const HttpException('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'first download, cache, rejected HTML and corrupt cache recovery',
    () async {
      final dir = await Directory.systemTemp.createTemp('school-calendar-test');
      final image = schoolCalendarImages.first;
      final data = await rootBundle.load('assets/app_icon.png');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      var valid = true;
      final store = SchoolCalendarStore(
        directory: () async => dir,
        client: MockClient((request) async {
          expect(request.url.toString(), image.url);
          return valid
              ? http.Response.bytes(bytes, 200)
              : http.Response('<html>captcha</html>', 200);
        }),
      );
      try {
        valid = false;
        await expectLater(store.load(image), throwsA(anything));
        valid = true;
        expect((await store.load(image)).$1, bytes);
        final refreshed = await store.refresh(image);
        expect(refreshed.$1, bytes);
        expect((await store.load(image)).$2, isNotNull);
        valid = false;
        await expectLater(store.refresh(image), throwsA(anything));
        expect((await store.load(image)).$1, bytes);
        await File('${dir.path}/school-calendar-${image.id}.jpg')
            .writeAsString('broken');
        await expectLater(store.load(image), throwsA(anything));
        valid = true;
        expect((await store.load(image)).$1, bytes);
      } finally {
        store.dispose();
        await dir.delete(recursive: true);
      }
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'calendar offline view, tabs, zoom and refresh failure at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 850);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final data = await rootBundle.load('assets/app_icon.png');
        final store = MemoryCalendarStore(data.buffer.asUint8List());
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: SchoolCalendarScreen(store: store),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await tester.tap(find.text('作息时间'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('官方作息时间，可放大查看'), findsOneWidget);
        await tester.tap(find.byTooltip('更新当前图片'));
        await tester.pumpAndSettle();
        expect(find.textContaining('更新失败'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        await tester.tap(find.byTooltip('还原缩放'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        store.dispose();
      },
    );
  }
  testWidgets('first view without network explains and offers retry', (
    tester,
  ) async {
    final store = _OfflineCalendarStore();
    await tester.pumpWidget(
      MaterialApp(home: SchoolCalendarScreen(store: store)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('请联网后点右上角刷新'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets(
    'date dialog calendar reference returns without changing saved date',
    (tester) async {
      DateTime? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => TeachingStartDialog(
                    term: const Term(2026, 1),
                    currentDate: DateTime(2026, 9, 7),
                    onSave: (value) => saved = value,
                  ),
                ),
                child: const Text('设置'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('参考官方校历'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SchoolCalendarScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.textContaining('2026 年 9 月 7 日'), findsOneWidget);
      await tester.tap(find.text('使用校历推荐 · 2026-08-31'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.textContaining('2026 年 8 月 31 日'), findsOneWidget);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(saved, DateTime(2026, 8, 31));
      expect(tester.takeException(), isNull);
    },
  );
}

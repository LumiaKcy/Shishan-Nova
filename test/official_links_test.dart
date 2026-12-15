import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/views/official_links.dart';

void main() {
  testWidgets(
    'official browser bridge validates target and offers copy fallback',
    (tester) async {
      const channel = MethodChannel('dev.shishan.campus/official_links');
      var opened = 0, available = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'open');
        expect(call.arguments, {'url': 'https://ykt.hzau.edu.cn/'});
        opened++;
        return available;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('test'))),
      );
      final context = tester.element(find.byType(Scaffold));
      await openOfficialLink(context, 'https://ykt.hzau.edu.cn/');
      expect(opened, 1);
      for (final url in [
        'https://hzau.edu.cn.evil.test/',
        'javascript:alert(1)',
        'http://ykt.hzau.edu.cn/',
        'https://user@ykt.hzau.edu.cn/',
      ]) {
        await openOfficialLink(context, url);
      }
      expect(opened, 1);
      available = false;
      final pending = openOfficialLink(context, 'https://ykt.hzau.edu.cn/');
      await tester.pumpAndSettle();
      expect(find.text('复制地址'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await pending;
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'official phone bridge validates allowlist and offers copy fallback',
    (tester) async {
      const channel = MethodChannel('dev.shishan.campus/official_links');
      final dialed = <String>[];
      var available = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'dial');
        final args = Map<String, dynamic>.from(call.arguments as Map);
        dialed.add(args['phone'] as String);
        return available;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('test'))),
      );
      final context = tester.element(find.byType(Scaffold));
      await dialOfficialPhone(context, '027-87671141');
      await dialOfficialPhone(context, '027-87671181');
      expect(dialed, ['027-87671141', '027-87671181']);
      for (final bad in [
        '110',
        '027-87671141;123',
        'tel:027-87671141',
        '*#06#',
        '',
      ]) {
        await dialOfficialPhone(context, bad);
      }
      expect(dialed.length, 2);
      available = false;
      final pending = dialOfficialPhone(context, '027-87671142');
      await tester.pumpAndSettle();
      expect(find.text('复制号码'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await pending;
      expect(tester.takeException(), isNull);
    },
  );
}

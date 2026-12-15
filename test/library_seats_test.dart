import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/views/loans.dart';
import 'package:shishan_campus/services/library_seats.dart';
import 'package:shishan_campus/views/library_seats.dart';

void main() {
  test('loan count is required even for an empty list', () {
    expect(Loans.parse('{"code":0,"data":{"borrowCount":"0"}}').count, 0);
    for (final raw in [
      '{"code":0,"data":{}}',
      '{"code":401,"data":{"borrowCount":0}}',
    ]) {
      expect(() => Loans.parse(raw), throwsFormatException);
    }
  });
  test('partial loan details preserve totals', () {
    final loans = Loans.parse(
      '{"code":0,"data":{"borrowCount":2,"bookPastDue":1,"bookArrearage":"0.5","shouldRepayList":[{"shouldRepayBookName":"植物学","shouldRepayBookDate":"2026-12-29"}]}}',
    );
    expect(loans.items.single, (title: '植物学', date: '2026-12-29'));
    expect(loans.count, 2);
    expect(loans.overdue, 1);
    expect(loans.fee, '0.50');
  });
  testWidgets('only final confirmation submits a seat reservation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final c = CampusController();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    int posts = 0;
    final api = SeatService(
      connect: () async => 'JSESSIONID=test',
      client: MockClient((req) async {
        expect(req.url.host, 'libseat.hzau.edu.cn');
        expect(req.url.scheme, 'https');
        if (req.method == 'POST') {
          posts++;
          expect(req.bodyFields['seat'], '12');
          expect(req.bodyFields['start'], '720');
          expect(req.bodyFields['end'], '780');
        }
        final body = switch (req.url.path) {
          '/freeBook/ajaxSearch' => jsonEncode({
            'seatStr': '<li id="seat_12" title="座位空闲"><dt>001</dt></li><li id="seat_14" title="已预约"><dt>002</dt></li>',
          }),
          '/freeBook/ajaxGetTime' => '<a time="720">12:00</a>',
          '/freeBook/ajaxGetEndTime' => '<a time="780">13:00</a>',
          '/self' => '<form id="reserveForm"><input type="hidden" name="SYNCHRONIZER_TOKEN" value="mock"><input type="hidden" name="SYNCHRONIZER_URI" value="/self"></form>',
          '/selfRes' => '系统已经为您预定好了座位',
          _ => throw StateError('unexpected request'),
        };
        return http.Response.bytes(utf8.encode(body), 200);
      }),
    );
    addTearDown(api.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibrarySeats(controller: c, service: api),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('查询空位');
    expect(find.text('002'), findsNothing);
    for (final label in ['001', '12:00', '13:00', '预约此座位', '取消', '预约此座位']) {
      await tap(label);
    }
    expect(posts, 0);
    await tap('提交预约');
    expect(posts, 1);
    expect(find.textContaining('预约成功'), findsOneWidget);
  });
}

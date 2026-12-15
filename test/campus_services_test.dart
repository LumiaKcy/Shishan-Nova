import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/service_request.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/campus_services.dart';

Map<String, dynamic> course({String code = 'CLASS-A'}) => {
  'classCode': code,
  'cname': '测试植物学',
  'tname': '教师甲',
  'weekday': '星期六',
  'classTime': '1-6节',
  'week': '7-9周(单),10周',
  'schoolYear': '2026',
  'schoolTerm': '1',
  'siteName': '测试教室',
  'className': '测试教学班',
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('free room site and available floors follow original selectors', () {
    expect(
      FreeRoomQuery(
        date: DateTime(2026, 11, 10),
        building: 2,
        block: 'B',
        floor: 1,
      ).parameters,
      {'dateStr': '2026-11-10', 'siteName': '三教B1'},
    );
    expect(
      FreeRoomQuery(
        date: DateTime(2026, 11, 10),
        building: 0,
        block: 'C',
        floor: 5,
      ).site,
      '一教5',
    );
    expect(FreeRoomQuery.availableFloors(1, 'B'), [1, 2, 3, 4]);
    expect(FreeRoomQuery.availableFloors(3, 'A'), [1, 2, 3, 4]);
    expect(
      () => FreeRoomQuery(
        date: DateTime.now(),
        building: 3,
        block: 'C',
        floor: 5,
      ),
      throwsA(isA<ApiException>()),
    );
  });
  test(
    'free room nested envelope and unknown cells do not invent free time',
    () {
      final q = FreeRoomQuery(date: DateTime(2026, 11, 10), floor: 2);
      final rows = parseFreeRooms({
        'data': {
          'code': 2,
          'data': [
            [0, 1, 2, 3, null],
            ['0', -1, 9],
            null,
          ],
        },
      }, q);
      expect(rows.map((r) => r.number), [201, 202, 203]);
      expect(rows.first.periods, [
        RoomStatus.free,
        RoomStatus.busy,
        RoomStatus.exam,
        RoomStatus.borrowed,
        RoomStatus.unknown,
      ]);
      expect(rows[1].periods[0], RoomStatus.free);
      expect(
        rows[1].periods.skip(1).every((s) => s == RoomStatus.unknown),
        true,
      );
      expect(rows[2].freeFor({0}), false);
      expect(rows[0].freeFor({0}), true);
      expect(rows[0].freeFor({0, 1}), false);
      expect(rows[0].freeFor({}), false);
    },
  );
  test('free room failures and malformed matrix differ from a successful empty result', () {
    final q = FreeRoomQuery(date: DateTime.now());
    expect(parseFreeRooms({'data': []}, q), isEmpty);
    for (final response in [
      {
        'data': {'code': 1, 'msg': 'failed', 'data': []},
      },
      {
        'data': ['invalid'],
      },
      {'data': null},
    ]) {
      expect(() => parseFreeRooms(response, q), throwsA(isA<ApiException>()));
    }
  });
  test(
    'rub search preserves original human weekday, term and class identity',
    () {
      final row = parseRubCourses({
        'data': [course()],
      }).single;
      expect(row.code, 'CLASS-A');
      expect(row.dayLabel, '星期六');
      expect(row.termLabel, '2026–2027 · 第 1 学期');
      expect(row.weeks, '7-9周(单),10周');
      expect(
        () => RubCourse.fromJson({'cname': 'no-code'}),
        throwsA(isA<ApiException>()),
      );
    },
  );
  test(
    'rub details contain all teaching times and reject a mismatched class',
    () {
      final detail = RubDetail.fromResponse({
        'data': {
          'rubList': [course()],
          'tableRes': [
            {
              'name': '测试植物学',
              'day': 6,
              'period': 1,
              'length': 6,
              'weeks': [7, 9, 10],
              'week': '7-9周(单),10周',
              'room': '测试教室',
            },
          ],
        },
      }, 'CLASS-A');
      expect(detail.arrangements.single.schedule, '周六 · 第 1–6 节');
      expect(detail.arrangements.single.weeks, '7-9周(单),10周');
      expect(
        () => RubDetail.fromResponse({
          'data': {
            'rubList': [course(code: 'WRONG')],
          },
        }, 'CLASS-A'),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => RubDetail.fromResponse({'data': {}}, 'CLASS-A'),
        throwsA(isA<ApiException>()),
      );
      expect(
        RubDetail.fromResponse({
          'data': {'rubList': [], 'tableRes': []},
        }, 'CLASS-A').courses,
        isEmpty,
      );
    },
  );
  test('dorm uses text/value fields rather than internal database IDs', () {
    final room = parseDormRooms({
      'data': [
        {'id': 123, 'value': 'ROOM-CODE', 'text': '101'},
      ],
    }).single;
    expect(room.name, '101');
    expect(room.code, 'ROOM-CODE');
    expect(DormRoom.fromJson(room.toJson()).code, 'ROOM-CODE');
    expect(
      () => parseDormRooms({
        'data': [
          {'value': null, 'text': '101'},
        ],
      }),
      throwsA(isA<ApiException>()),
    );
  });
  test('power balances preserve zero, negative and missing values', () {
    expect(
      PowerBalance.fromResponse({
        'data': {'value': 0, 'lastTime': '原始抄表时间', 'code': 'R'},
      }, 'R').balance,
      0,
    );
    expect(
      PowerBalance.fromResponse({
        'data': {'value': '-2.5'},
      }, 'R').balance,
      -2.5,
    );
    expect(
      PowerBalance.fromResponse({
        'data': {'value': null},
      }, 'R').balance,
      null,
    );
    expect(
      PowerBalance.fromResponse({
        'data': {'lastTime': '原始抄表时间'},
      }, 'R').lastTime,
      '原始抄表时间',
    );
    for (final v in ['NaN', 'Infinity', 'invalid']) {
      expect(
        () => PowerBalance.fromResponse({
          'data': {'value': v},
        }, 'R'),
        throwsA(isA<ApiException>()),
      );
    }
    expect(
      () => PowerBalance.fromResponse({
        'data': {'code': 'WRONG', 'value': 1},
      }, 'R'),
      throwsA(isA<ApiException>()),
    );
  });
  test(
    'running records retain raw per-semester count and exemption values',
    () {
      final data = SouthLakeRecords.fromResponse({
        'data': {
          'name': '测试同学',
          'schoolId': 'fixture',
          'items': [
            {
              'term': '2026-2027-1',
              'num': 0,
              'concession': null,
              'noConcession': '尚未同步',
              'plus': '原始字段',
            },
          ],
        },
      });
      expect(data.records.single.count, '0');
      expect(data.records.single.concession, '');
      expect(data.records.single.noConcession, '尚未同步');
      expect(
        SouthLakeRecords.fromResponse({'data': data.toJson()})
            .records
            .single
            .term,
        '2026-2027-1',
      );
      expect(
        SouthLakeRecords.fromResponse({
          'data': {'items': []},
        }).records,
        isEmpty,
      );
      expect(
        () => SouthLakeRecords.fromResponse({'data': {}}),
        throwsA(isA<ApiException>()),
      );
    },
  );

  test(
    'late request results and failures cannot overwrite a newer query',
    () async {
      final r = ServiceRequest<String>(),
          first = Completer<String>(),
          second = Completer<String>();
      final a = r.run(() => first.future), b = r.run(() => second.future);
      second.complete('new');
      await b;
      first.completeError(ApiException('old error'));
      await a;
      expect(r.value, 'new');
      expect(r.error, null);
      expect(r.busy, false);
      r.invalidate();
      expect(r.value, null);
      expect(r.requested, false);
      r.dispose();
    },
  );
  test('disposed requests stop publishing, failure retains old result with its timestamp', () async {
    final r = ServiceRequest<String>();
    r.restore('cached', 123);
    await r.run(() async => throw ApiException('failed'));
    expect(r.value, 'cached');
    expect(r.updatedAt, 123);
    expect(r.error, 'failed');
    final completer = Completer<String>();
    final pending = r.run(() => completer.future);
    r.dispose();
    completer.complete('late');
    await pending;
  });
}

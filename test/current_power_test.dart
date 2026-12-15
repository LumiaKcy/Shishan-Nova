import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/views/official_power_screen.dart';

void main() {
  const data = {
    'status': 'ok',
    'username': '20250001',
    'buildingName': '博园',
    'floorNum': '2',
    'roomNo': '201',
    'balance': '-1.32',
  };
  test('current room and negative balance', () {
    final r = CurrentPower.parse(data, '20250001');
    expect(r.room, '博园-2楼-201');
    expect(r.amount, -1.32);
  });
  test('missing or mismatched data is never recorded as zero', () {
    for (final d in [
      null,
      {'status': 'empty'},
      {'status': 'login'},
      {...data, 'balance': 'NaN'},
      {...data, 'username': '20250002'},
    ]) {
      expect(
        () => CurrentPower.parse(d, '20250001'),
        throwsA(isA<ApiException>()),
      );
    }
  });
}

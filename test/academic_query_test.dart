import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/academic_query.dart';
import 'package:shishan_campus/services/official_academic_reader.dart';

void main() {
  const term = Term(2026, 1);
  const user = '20260001';
  test('timetable verifies school owner, week parity, slots and unscheduled courses', () {
    final data = {
      'xsxx': {'XH': user, 'XNM': '2026', 'XQM': '3'},
      'kbList': [
        {
          'kcmc': '数学',
          'xqj': 2,
          'jcs': '3-4',
          'zcd': '1-5周(单),8周',
          'cdmc': 'A102',
          'xf': '2.5',
          'khfsmc': '考试',
        },
      ],
      'sjkList': [
        {'qtkcgs': '实践◇说明', 'xf': 1},
      ],
    };
    final r = AcademicQuery.timetable(data, term, user);
    expect(r['courses'].single['weeks'], [1, 3, 5, 8]);
    expect(r['courses'].single['length'], 2);
    expect(r['unscheduled'].single['name'], '实践');
    expect(
      () => AcademicQuery.timetable(data, term, '20260002'),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => AcademicQuery.timetable(data, const Term(2026, 2), user),
      throwsFormatException,
    );
  });
  test(
    'empty first score page finishes without pagination or cache payload',
    () async {
      final result = await AcademicQuery.grid(
        OfficialAcademicPage.scores,
        term,
        user,
        (i) async {
          expect(i, 1);
          return {'items': [], 'currentPage': 1, 'totalResult': '0'};
        },
      );
      expect(result['noScores'], isTrue);
      expect(result.containsKey('rows'), isFalse);
    },
  );
  test('errors and incomplete records are not unpublished grades', () async {
    for (final data in <AcademicJson>[
      {'items': [], 'currentPage': 1, 'totalResult': 1},
      {'items': [], 'currentPage': 1, 'totalResult': 0, 'success': false},
      {'items': [], 'currentPage': 1, 'totalResult': 0, 'code': 403},
    ]) {
      await expectLater(
        AcademicQuery.grid(
          OfficialAcademicPage.scores,
          term,
          user,
          (_) async => data,
        ),
        throwsFormatException,
      );
    }
  });
  for (final page in OfficialAcademicPage.values) {
    test('pagination and wrong semester rejection for ${page.name}', () async {
      Future<AcademicJson> load(int i) async => {
        'currentPage': i,
        'totalResult': 2,
        'items': [
          {
            'xh': user,
            'xnmc': '2026-2027',
            'xnmmc': '2026-2027',
            'xqmmc': '1',
            'kcmc': '课$i',
            'cj': 80,
            'xf': 1,
            'jd': 3,
            'kssj': '待定',
          },
        ],
      };
      final r = await AcademicQuery.grid(page, term, user, load);
      expect(r['rows'], hasLength(2));
      await expectLater(
        AcademicQuery.grid(page, const Term(2026, 2), user, load),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        AcademicQuery.grid(page, term, user, (_) => load(1)),
        throwsFormatException,
      );
    });
  }
}

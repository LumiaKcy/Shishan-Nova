import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shishan_campus/services/official_library.dart';
import 'package:shishan_campus/services/official_clubs.dart';

import 'support/official_directory_fixtures.dart';

import 'package:shishan_campus/controllers/library_clubs_controller.dart';
import 'package:shishan_campus/models/library_clubs.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/services/public_content.dart';

Map<String, dynamic> book(String no) => {
  'name': '图书$no',
  'rd': 'RD$no',
  'no': no,
  'author': '作者',
  'publish': '出版信息',
};
Map<String, dynamic> page(int p, List<String> ids, {int? total = 4}) => {
  'page': p,
  'totalCnt': ?total,
  'bookList': ids.map(book).toList(),
};
Map<String, dynamic> club(int id) => {
  'id': id,
  'name': '社团$id',
  'avatar': '/logo.png',
  'introduction': '介绍$id',
  'contact': ['交流群:001:002'],
};
void main() {
  test(
    'book page deduplicates identities and stops at total or empty page',
    () {
      final first = LibraryPage.fromResponse({
        'data': page(1, ['1', '1', '2']),
      }, 1);
      expect(first.books.length, 2);
      expect(first.hasMore, true);
      final merged = first.append(
        LibraryPage.fromResponse({
          'data': page(2, ['2', '3', '4']),
        }, 2),
      );
      expect(merged.books.map((book) => book.no), ['1', '2', '3', '4']);
      expect(merged.hasMore, false);
      expect(
        first
            .append(LibraryPage.fromResponse({'data': page(2, [])}, 2))
            .hasMore,
        false,
      );
      expect(
        () => first.append(
          LibraryPage.fromResponse({
            'data': page(2, ['1', '2']),
          }, 2),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => LibraryPage.fromResponse({
          'data': page(2, ['1']),
        }, 1),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => LibraryPage.fromResponse({'data': {}}, 1),
        throwsA(isA<ApiException>()),
      );
      expect(
        LibraryPage.fromResponse({
          'data': page(1, ['1'], total: null),
        }, 1).hasMore,
        true,
      );
    },
  );
  test(
    'book detail preserves raw holdings and missing status is never available',
    () {
      final selected = LibraryBook.fromJson(book('1'));
      final detail = LibraryBookDetail.fromResponse({
        'data': {
          'title': '图书1',
          'siteList': [
            {
              'room': '密集书库',
              'location': '无定位',
              'status': '已借出',
              'number': '001',
            },
            {},
          ],
        },
      }, selected);
      expect(detail.sites.first.status, '已借出');
      expect(detail.sites.last.status, '');
      expect(detail.isbn, '');
      expect(
        LibraryBookDetail.fromResponse({
          'data': {'title': '图书1'},
        }, selected).sites,
        isEmpty,
      );
      expect(
        () => LibraryBookDetail.fromResponse({
          'data': {'title': 'other', 'no': '2'},
        }, selected),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => LibraryBookDetail.fromResponse({'data': {}}, selected),
        throwsA(isA<ApiException>()),
      );
    },
  );
  test('club grouped letters retain empty groups, deduplicate and validate detail ID', () {
    final rows = parseClubList({
      'data': [
        [club(1)],
        [],
        [club(2), club(1)],
      ],
    });
    expect(rows.map((club) => club.index), ['A', 'C']);
    expect(rows.first.contacts, ['交流群:001:002']);
    expect(clubContact(rows.first.contacts.single), ('交流群', '001:002'));
    expect(clubContact('电话：001'), ('电话', '001'));
    expect(clubContact('https://example.com/a:b'), (
      '联系方式',
      'https://example.com/a:b',
    ));
    expect(parseClubList({'data': []}), isEmpty);
    expect(() => parseClubList({'data': null}), throwsA(isA<ApiException>()));
    expect(
      () => CampusClub.detail({'data': club(2)}, 1),
      throwsA(isA<ApiException>()),
    );
  });
  test(
    'public text and image URL handling preserve content without running HTML',
    () {
      expect(
        libraryDescription(
          '<p>书 &amp; 人</p><p>第二段<br>第三行</p><script>bad()</script>',
        ),
        '书 & 人\n第二段\n第三行',
      );
      expect(clubImageUrl('/logo.png'), isNull);
      expect(
        clubImageUrl('http://tw.hzau.edu.cn/a.png'),
        'https://tw.hzau.edu.cn/a.png',
      );
      expect(clubImageUrl('javascript:bad()'), null);
      expect(clubImageUrl(''), null);
    },
  );
  test(
    'official catalogue encodes query and uses the requested search field',
    () async {
      final library = OfficialLibrary(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.host, '218.199.76.7');
          expect(request.url.queryParameters, {
            'func': 'find-b',
            'request': 'A & / 书',
            'find_code': 'WTI',
            'local_base': 'HZA01',
          });
          return cataloguePage(1, ['1']);
        }),
      );
      expect(
        (await library.search(const BookQuery('A & / 书', BookSearchType.title)))
            .books
            .single
            .no,
        '1',
      );
    },
  );
  test(
    'changing a search discards older results and stale pagination',
    () async {
      final waiting = Completer<http.Response>();
      final directory = OfficialLibrary(
        client: MockClient((request) async {
          final q = request.url.queryParameters;
          if (q['func'] == 'short-jump') return waiting.future;
          return cataloguePage(1, [
            q['request'] == '旧' ? '1' : '9',
          ], more: q['request'] == '旧');
        }),
      );
      final c = LibraryController(directory: directory);
      await c.submit('旧', BookSearchType.keyword);
      final more = c.more();
      await c.submit('新', BookSearchType.author);
      waiting.complete(cataloguePage(2, ['2']));
      await more;
      expect(c.query!.keyword, '新');
      expect(c.query!.type, BookSearchType.author);
      expect(c.search.value!.books.single.no, '9');
      expect(c.search.value!.page, 1);
      c.dispose();
    },
  );
  test('failed page remains retryable and concurrent load-more requests are suppressed', () async {
    var attempts = 0;
    final waiting = Completer<http.Response>();
    final c = LibraryController(
      directory: OfficialLibrary(
        client: MockClient((request) async {
          if (request.url.queryParameters['func'] == 'find-b') {
            return cataloguePage(1, ['1'], more: true);
          }
          attempts++;
          return attempts == 1
              ? http.Response('unavailable', 503)
              : waiting.future;
        }),
      ),
    );
    await c.submit('书', BookSearchType.keyword);
    await c.more();
    expect(c.search.value!.page, 1);
    expect(c.search.error, isNotNull);
    final retry = c.more();
    await c.more();
    await Future<void>.delayed(Duration.zero);
    expect(attempts, 2);
    waiting.complete(cataloguePage(2, ['2']));
    await retry;
    expect(c.search.value!.books.length, 2);
    expect(c.search.value!.hasMore, false);
    c.dispose();
  });
  test(
    'public club roster and detail use only the affiliated public notice',
    () async {
      final c = ClubsController(
        directory: OfficialClubs(
          client: MockClient((request) async {
            expect(request.url.toString(), OfficialClubs.reviewUrl);
            return roster(2);
          }),
        ),
      );
      await c.load();
      expect(c.filtered.length, 2);
      c.choose(c.filtered.last);
      expect(c.selected?.reviewYear, '2025');
      expect(c.selected?.reviewGrade, 'A');
      c.filter('读书社1');
      expect(c.filtered.single.id, 1);
      expect(c.selected, null);
      c.dispose();
    },
  );
}

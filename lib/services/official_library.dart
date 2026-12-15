import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../models/library_clubs.dart';
import '../models/models.dart';

/// The library homepage links to this public, anonymous Aleph catalogue.
class OfficialLibrary {
  static final _base = Uri.parse('http://218.199.76.7:8991/F/');
  static const homepage = 'https://lib.hzau.edu.cn/';
  final http.Client _client;
  final bool _ownsClient;

  OfficialLibrary({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Future<LibraryPage> search(BookQuery query) async {
    final first = _base.replace(
      queryParameters: {
        'func': 'find-b',
        'find_code': query.type.code.toUpperCase(),
        'request': query.keyword,
        'local_base': 'HZA01',
      },
    );
    final initial = await _get(first);
    if (initial.querySelector('title')?.text.trim() != 'PDS SSO') {
      return _list(initial, 1);
    }

    // The catalogue's guest page exposes this navigation in inline JavaScript.
    // Follow only the observed anonymous entry and never execute the HTML.
    final scripts = initial
        .querySelectorAll('script')
        .map((e) => e.text)
        .join('\n');
    final raw = RegExp(r"""var url\s*=\s*['"]([^'"]+)['"]""")
        .firstMatch(scripts)
        ?.group(1);
    final pds = raw == null ? null : _base.resolve(raw);
    if (pds == null ||
        !_schoolHost(pds) ||
        pds.path != '/pds' ||
        pds.queryParameters['func'] != 'sso' ||
        pds.queryParameters['calling_system'] != 'aleph') {
      throw ApiException('官方馆藏匿名入口已变更');
    }
    final returnedSearch = Uri.tryParse(pds.queryParameters['url'] ?? '');
    if (returnedSearch == null ||
        !_catalogueUrl(returnedSearch) ||
        returnedSearch.queryParameters['func'] != 'find-b' ||
        returnedSearch.queryParameters['request'] != query.keyword ||
        returnedSearch.queryParameters['find_code'] !=
            query.type.code.toUpperCase() ||
        returnedSearch.queryParameters['local_base'] != 'HZA01') {
      throw ApiException('官方馆藏匿名入口的检索条件不匹配');
    }
    final guest = await _get(pds);
    final forward = RegExp(
      r"""^\s*location\s*=\s*['"](/goto/[^'"]+)['"]\s*;?\s*$""",
    ).firstMatch(guest.body?.attributes['onload'] ?? '')?.group(1);
    final next = forward == null ? null : _base.resolve(forward);
    if (next == null || !_guestForward(next)) {
      throw ApiException('官方馆藏未返回匿名检索入口');
    }
    return _list(await _get(next), 1);
  }

  Future<LibraryPage> more(LibraryPage current) async {
    final next = current.nextPage;
    if (next == null || next.queryParameters['func'] != 'short-jump') {
      throw ApiException('馆藏分页链接已失效，请重新检索');
    }
    return _list(await _get(next), current.page + 1);
  }

  Future<LibraryBookDetail> detail(LibraryBook book) async {
    final record = book.catalogueRecord;
    if (record == null || record.queryParameters['func'] != 'full-set-set') {
      throw ApiException('馆藏详情链接已失效，请重新检索');
    }
    final document = await _get(record);
    final fields = _fields(document.querySelectorAll('td#bold'));
    if ((fields['题名'] ?? fields['正题名'] ?? '').isEmpty) {
      throw ApiException('官方馆藏未返回完整图书详情，请重新检索');
    }
    final holdings = book.catalogueHoldings;
    final sites = holdings == null
        ? const <BookSite>[]
        : _holdings(await _get(holdings));
    return LibraryBookDetail(
      title: fields['题名'] ?? fields['正题名'] ?? book.name,
      author: fields['个人著者'] ?? fields['团体著者'] ?? book.author,
      publisher: fields['出版发行'] ?? book.publish,
      isbn: fields['ISBN'] ?? fields['ISSN'] ?? '',
      classification: fields['中图分类号'] ?? fields['中图分类'] ?? '',
      bookInfo: fields['摘要'] ?? fields['内容提要'] ?? '',
      sites: sites,
    );
  }

  static LibraryPage _list(Document document, int page) {
    final books = <LibraryBook>[];
    final seen = <String>{};
    for (final table in document.querySelectorAll('table.items')) {
      final title = table.querySelector('.itemtitle a');
      final record = _link(title, 'full-set-set');
      final holdings = _link(table.querySelector('.libs a'), 'item-global');
      final name = _clean(title?.text ?? '');
      if (record == null || name.isEmpty) {
        throw ApiException('官方目录的书目格式已变更');
      }
      final fields = _fields(table.querySelectorAll('td.label1'));
      final book = LibraryBook(
        name: name,
        rd: holdings?.queryParameters['doc_library'] ?? 'HZA01',
        no:
            holdings?.queryParameters['doc_number'] ??
            '${record.queryParameters['set_number']}/${record.queryParameters['set_entry']}',
        author: fields['作者'] ?? '',
        publish: fields['出版社'] ?? '',
        catalogueRecord: record,
        catalogueHoldings: holdings,
      );
      if (seen.add(book.key)) books.add(book);
    }
    final body = _clean(document.body?.text ?? '');
    final count = RegExp(r'记录\s+(\d+)\s*-\s*(\d+)\s+of\s+(\d+)')
        .firstMatch(body);
    if (books.isEmpty || count == null) {
      final requested = document.getElementById('reqterm')?.attributes['value'];
      final emptyIndex =
          requested != null &&
          document.querySelector('title')?.text.contains('基本检索 - 结果') == true &&
          document
              .querySelectorAll('tr')
              .any(
                (row) =>
                    row.children.length == 2 &&
                    _clean(row.children.first.text).isEmpty &&
                    _clean(row.children.last.text) == requested,
              );
      if (books.isEmpty &&
          (emptyIndex ||
              RegExp(
                r'未检索到|没有找到|未找到相关|无匹配记录|没有记录|No\s+(?:records|results)',
                caseSensitive: false,
              ).hasMatch(body))) {
        return LibraryPage(const [], page, 0, false);
      }
      throw ApiException('官方馆藏结果未完整返回，请重新检索');
    }
    final start = int.parse(count.group(1)!);
    final end = int.parse(count.group(2)!);
    final total = int.parse(count.group(3)!);
    if (start != (page - 1) * 10 + 1 || end < start || end > total) {
      throw ApiException('官方馆藏返回的页码不匹配');
    }
    Uri? next;
    for (final anchor in document.querySelectorAll('a[href]')) {
      final jump = _link(anchor, 'short-jump');
      if (jump?.queryParameters['jump'] == '${end + 1}') {
        next = jump;
        break;
      }
    }
    // Aleph generates its pager links in the browser from the emitted URL.
    if (next == null && end < total) {
      final max = RegExp(r'最大显示记录\s*(\d+)\s*条').firstMatch(body);
      final pageLimit = max == null ? total : int.parse(max.group(1)!);
      final pager = document.querySelector('#nav script')?.text ?? '';
      final raw = RegExp(r'''["']([^"']+\?func=short-jump&jump=\d+)["']''')
          .firstMatch(pager)
          ?.group(1);
      final link = raw == null ? null : _base.resolve(raw);
      if (end < pageLimit && link != null && _catalogueUrl(link)) {
        next = link.replace(
          queryParameters: {...link.queryParameters, 'jump': '${end + 1}'},
        );
      }
    }
    return LibraryPage(
      List.unmodifiable(books),
      page,
      total,
      next != null,
      nextPage: next,
    );
  }

  static List<BookSite> _holdings(Document document) {
    for (final table in document.querySelectorAll('table')) {
      final rows = table
          .querySelectorAll('tr')
          .where((row) => row.parent == table || row.parent?.parent == table);
      final head = rows
          .where((row) => row.children.any((cell) => cell.localName == 'th'))
          .firstOrNull;
      if (head == null) continue;
      final labels = head.children.map((cell) => _clean(cell.text)).toList();
      final room = labels.indexOf('馆藏地');
      final shelf = labels.indexOf('索书号');
      final state = labels.indexOf('单册状态');
      final due = labels.indexOf('应还日期');
      final barcode = labels.indexOf('条码');
      if ([room, shelf, state, due, barcode].contains(-1)) continue;
      return [
        for (final row in rows)
          if (row != head && row.children.length == labels.length)
            BookSite(
              _clean(row.children[room].text),
              _clean(row.children[shelf].text),
              [row.children[state], row.children[due]]
                  .map((cell) => _clean(cell.text))
                  .where((text) => text.isNotEmpty)
                  .join(' · '),
              _clean(row.children[barcode].text),
            ),
      ];
    }
    throw ApiException('官方馆藏未返回单册状态表');
  }

  static String _clean(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  static Map<String, String> _fields(List<Element> labels) => {
    for (final label in labels)
      if (label.nextElementSibling case final Element value)
        _clean(label.text).replaceFirst(RegExp(r'[:：]$'), ''): _clean(
          value.text,
        ),
  };

  static Uri? _link(Element? anchor, String function) {
    final raw = anchor?.attributes['href'];
    if (raw == null) return null;
    final uri = _base.resolve(raw);
    return _catalogueUrl(uri) && uri.queryParameters['func'] == function
        ? uri
        : null;
  }

  static bool _schoolHost(Uri uri) =>
      uri.scheme == 'http' &&
      uri.host == _base.host &&
      uri.port == _base.port &&
      uri.userInfo.isEmpty;
  static bool _catalogueUrl(Uri uri) =>
      _schoolHost(uri) &&
      RegExp(r'^/F/(?:[A-Z0-9]+-\d+)?$').hasMatch(uri.path) &&
      const {
        'find-b',
        'short-jump',
        'full-set-set',
        'item-global',
      }.contains(uri.queryParameters['func']);
  static bool _guestForward(Uri uri) {
    if (!_schoolHost(uri) || !uri.path.startsWith('/goto/')) return false;
    final target = Uri.tryParse(
      uri.toString().substring(uri.origin.length + 6),
    );
    return target != null &&
        _catalogueUrl(target) &&
        target.queryParameters['func'] == 'find-b';
  }

  Future<Document> _get(Uri start) async {
    var uri = start;
    for (var hop = 0; hop < 4; hop++) {
      if (!_catalogueUrl(uri) &&
          !_guestForward(uri) &&
          !(_schoolHost(uri) &&
              uri.path == '/pds' &&
              uri.queryParameters['func'] == 'sso')) {
        throw ApiException('官方馆藏返回了无法识别的链接');
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers['location'];
        await response.stream.drain<void>().timeout(
          const Duration(seconds: 15),
        );
        if (location == null) break;
        uri = uri.resolve(location);
        continue;
      }
      final body = await response.stream.takeUntilLimit().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200) break;
      return html.parse(utf8.decode(body, allowMalformed: true));
    }
    throw ApiException('官方馆藏暂时无法读取，请检查网络后重试');
  }
}

extension on Stream<List<int>> {
  Future<List<int>> takeUntilLimit() async {
    final content = <int>[];
    await for (final chunk in this) {
      if (content.length + chunk.length > 1500000) {
        throw ApiException('官方馆藏页面过大，请缩小检索范围');
      }
      content.addAll(chunk);
    }
    return content;
  }
}

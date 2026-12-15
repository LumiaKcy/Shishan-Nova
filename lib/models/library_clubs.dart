import 'models.dart';

String _text(dynamic value) =>
    value is String || value is num ? value.toString().trim() : '';
Map<String, dynamic> _object(dynamic value) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw ApiException('返回的数据格式异常，请稍后重试');
  }
  return Map<String, dynamic>.from(value);
}

List<dynamic> _array(dynamic value) {
  if (value is! List) throw ApiException('返回的列表格式异常，请稍后重试');
  return value;
}

int? _integer(dynamic value) => int.tryParse(_text(value));

enum BookSearchType {
  keyword('wrd', '关键词'),
  title('wti', '书名'),
  author('wau', '作者');

  final String code, label;
  const BookSearchType(this.code, this.label);
}

class BookQuery {
  final String keyword;
  final BookSearchType type;
  const BookQuery(this.keyword, this.type);
  Map<String, String> parameters(int page) => {
    'kw': keyword,
    'searchType': type.code,
    'page': '$page',
  };
}

class LibraryBook {
  final String name, author, publish, rd, no;
  final Uri? catalogueRecord, catalogueHoldings;
  const LibraryBook({
    required this.name,
    required this.rd,
    required this.no,
    this.author = '',
    this.publish = '',
    this.catalogueRecord,
    this.catalogueHoldings,
  });
  String get key => '$rd\u0000$no';
  factory LibraryBook.fromJson(Map<String, dynamic> row) {
    final book = LibraryBook(
      name: _text(row['name']),
      author: _text(row['author']),
      publish: _text(row['publish']),
      rd: _text(row['rd']),
      no: _text(row['no']),
    );
    if (book.name.isEmpty || book.rd.isEmpty || book.no.isEmpty) {
      throw ApiException('图书缺少名称或检索编号，请稍后重试');
    }
    return book;
  }
}

class LibraryPage {
  final List<LibraryBook> books;
  final int page;
  final int? total;
  final bool hasMore;
  final Uri? nextPage;
  const LibraryPage(
    this.books,
    this.page,
    this.total,
    this.hasMore, {
    this.nextPage,
  });
  factory LibraryPage.fromResponse(
    Map<String, dynamic> root,
    int requestedPage,
  ) {
    final data = _object(root['data']);
    final page = _integer(data['page']);
    final total = _integer(data['totalCnt']);
    if (page != null && page != requestedPage) {
      throw ApiException('返回页码不匹配，请重试');
    }
    if (total != null && total < 0) throw ApiException('图书总数异常，请重试');
    final books = <LibraryBook>[], seen = <String>{};
    for (final row in _array(data['bookList'])) {
      final book = LibraryBook.fromJson(_object(row));
      if (seen.add(book.key)) books.add(book);
    }
    return LibraryPage(
      List.unmodifiable(books),
      requestedPage,
      total,
      books.isNotEmpty && (total == null || books.length < total),
    );
  }
  LibraryPage append(LibraryPage next) {
    if (next.page != page + 1) throw ApiException('分页顺序异常，请重新搜索');
    final seen = books.map((book) => book.key).toSet();
    final added = next.books.where((book) => seen.add(book.key)).toList();
    if (next.books.isNotEmpty && added.isEmpty) {
      throw ApiException('接口重复返回上一页，未添加重复图书，请重试');
    }
    final combined = [...books, ...added];
    final count = next.total ?? total;
    return LibraryPage(
      List.unmodifiable(combined),
      next.page,
      count,
      next.hasMore && (count == null || combined.length < count),
      nextPage: next.nextPage,
    );
  }
}

class BookSite {
  final String room, location, status, number;
  const BookSite(this.room, this.location, this.status, this.number);
  factory BookSite.fromJson(Map<String, dynamic> row) => BookSite(
    _text(row['room']),
    _text(row['location']),
    _text(row['status']),
    _text(row['number']),
  );
}

class LibraryBookDetail {
  final String title,
      author,
      publisher,
      isbn,
      classification,
      bookInfo,
      authorInfo;
  final List<BookSite> sites;
  const LibraryBookDetail({
    this.title = '',
    this.author = '',
    this.publisher = '',
    this.isbn = '',
    this.classification = '',
    this.bookInfo = '',
    this.authorInfo = '',
    this.sites = const [],
  });
  factory LibraryBookDetail.fromResponse(
    Map<String, dynamic> root,
    LibraryBook selected,
  ) {
    final data = _object(root['data']);
    if (data.isEmpty) throw ApiException('暂无图书详情，请稍后重试');
    for (final field in ['rd', 'no']) {
      final actual = _text(data[field]);
      if (actual.isNotEmpty &&
          actual != (field == 'rd' ? selected.rd : selected.no)) {
        throw ApiException('图书编号不匹配，请重试');
      }
    }
    return LibraryBookDetail(
      title: _text(data['title']),
      author: _text(data['author']),
      publisher: _text(data['publisher']),
      isbn: _text(data['isbn']),
      classification: _text(data['classification']),
      bookInfo: _text(data['bookInfo']),
      authorInfo: _text(data['authorInfo']),
      sites: data['siteList'] == null
          ? []
          : _array(data['siteList'])
                .map((row) => BookSite.fromJson(_object(row)))
                .toList(),
    );
  }
}

class CampusClub {
  final int id;
  final String name, avatar, introduction, index, reviewYear, reviewGrade;
  final List<String> contacts;
  const CampusClub({
    required this.id,
    required this.name,
    this.avatar = '',
    this.introduction = '',
    this.index = '',
    this.contacts = const [],
    this.reviewYear = '',
    this.reviewGrade = '',
  });
  factory CampusClub.fromJson(Map<String, dynamic> row, {String group = ''}) {
    final id = _integer(row['id']) ?? 0, name = _text(row['name']);
    if (id <= 0 || name.isEmpty) throw ApiException('社团缺少编号或名称，请重试');
    return CampusClub(
      id: id,
      name: name,
      avatar: _text(row['avatar']),
      introduction: _text(row['introduction']),
      index: _text(row['nameIndex']).isNotEmpty
          ? _text(row['nameIndex'])
          : group,
      contacts: row['contact'] == null
          ? []
          : _array(row['contact'])
                .map(_text)
                .where((text) => text.isNotEmpty)
                .toList(),
    );
  }
  factory CampusClub.detail(Map<String, dynamic> root, int expectedId) {
    final club = CampusClub.fromJson(_object(root['data']));
    if (club.id != expectedId) throw ApiException('社团编号不匹配，请重试');
    return club;
  }
}

List<CampusClub> parseClubList(Map<String, dynamic> root) {
  final result = <CampusClub>[], seen = <int>{};
  final groups = _array(root['data']);
  for (var i = 0; i < groups.length; i++) {
    final group = groups[i];
    final rows = group is List ? group : [group];
    final index = group is List && i < 26 ? String.fromCharCode(65 + i) : '';
    for (final row in rows) {
      final club = CampusClub.fromJson(_object(row), group: index);
      if (seen.add(club.id)) result.add(club);
    }
  }
  return List.unmodifiable(result);
}

/// Keep the label separate while preserving URLs and contacts without labels.
(String, String) clubContact(String raw) {
  final split = raw.indexOf(RegExp('[:：]'));
  if (split > 0 && !RegExp(r'^https?://', caseSensitive: false).hasMatch(raw)) {
    return (raw.substring(0, split).trim(), raw.substring(split + 1).trim());
  }
  return ('联系方式', raw);
}

String? clubImageUrl(String raw) {
  if (raw.trim().isEmpty) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (uri.host.isEmpty || uri.host != 'tw.hzau.edu.cn') return null;
  final resolved = uri;
  final secure = resolved.scheme == 'http'
      ? resolved.replace(scheme: 'https')
      : resolved;
  return secure.scheme == 'https' &&
          secure.host.isNotEmpty &&
          secure.userInfo.isEmpty
      ? secure.toString()
      : null;
}

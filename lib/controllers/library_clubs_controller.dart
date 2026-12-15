import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../models/library_clubs.dart';
import '../services/official_clubs.dart';
import '../services/official_library.dart';
import 'service_request.dart';

const demoLibraryBook = LibraryBook(
  name: '植物学（示例）',
  rd: 'DEMO',
  no: 'DEMO-1',
  author: '示例作者',
  publish: '演示出版社',
);
const demoClub = CampusClub(
  id: 1,
  name: '校园读书社（示例）',
  introduction: '这里展示社团简介。退出演示后可查询学校公开社团信息。',
  index: 'D',
  contacts: ['联系说明:此处为演示，无真实联系方式'],
);

class LibraryController extends ChangeNotifier {
  final OfficialLibrary directory;
  final bool demo;
  final search = ServiceRequest<LibraryPage>();
  final detail = ServiceRequest<LibraryBookDetail>();
  BookQuery? query;
  LibraryBook? selected;
  LibraryController({required this.directory, this.demo = false}) {
    search.addListener(notifyListeners);
    detail.addListener(notifyListeners);
  }
  void reset() {
    query = null;
    selected = null;
    search.invalidate();
    detail.invalidate();
    notifyListeners();
  }

  Future<void> submit(String keyword, BookSearchType type) async {
    reset();
    final text = keyword.trim();
    if (text.isEmpty) return;
    if (text.length > 120) {
      await search.run(() async => throw ApiException('关键词请控制在 120 字以内'));
      return;
    }
    final next = BookQuery(text, type);
    query = next;
    await search.run(
      () async => demo
          ? const LibraryPage([demoLibraryBook], 1, 1, false)
          : await directory.search(next),
    );
  }

  Future<void> more() async {
    final old = search.value;
    if (search.busy || old == null || !old.hasMore) return;
    await search.run(() async => old.append(await directory.more(old)));
  }

  Future<void> choose(LibraryBook book) async {
    selected = book;
    detail.invalidate();
    await detail.run(
      () async => demo
          ? const LibraryBookDetail(
              title: '植物学（示例）',
              author: '示例作者',
              publisher: '演示出版社',
              classification: '示例分类',
              bookInfo: '此处为图书简介示例。',
              sites: [BookSite('示例阅览室', '示例书架', '示例：在架上', 'DEMO')],
            )
          : await directory.detail(book),
    );
  }

  void closeDetail() {
    selected = null;
    detail.invalidate();
    notifyListeners();
  }

  @override
  void dispose() {
    search.dispose();
    detail.dispose();
    directory.dispose();
    super.dispose();
  }
}

class ClubsController extends ChangeNotifier {
  final OfficialClubs directory;
  final bool demo;
  final list = ServiceRequest<List<CampusClub>>();
  CampusClub? selected;
  String keyword = '';
  ClubsController({required this.directory, this.demo = false}) {
    list.addListener(notifyListeners);
  }
  List<CampusClub> get filtered {
    final text = keyword.trim().toLowerCase();
    return (list.value ?? [])
        .where(
          (club) =>
              club.name.toLowerCase().contains(text) ||
              club.index.toLowerCase() == text,
        )
        .toList();
  }

  Future<void> load() async {
    closeDetail();
    await list.run(() async => demo ? [demoClub] : await directory.load());
  }

  void filter(String text) {
    keyword = text;
    closeDetail();
  }

  void choose(CampusClub club) {
    selected = club;
    notifyListeners();
  }

  void closeDetail() {
    selected = null;
    notifyListeners();
  }

  @override
  void dispose() {
    list.dispose();
    super.dispose();
  }
}

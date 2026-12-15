import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../models/official_services.dart';
import '../services/official_store.dart';
import '../services/official_web.dart';
import 'service_request.dart';

class OfficialController extends ChangeNotifier {
  final OfficialWeb web;
  final OfficialStore store;
  final list = ServiceRequest<OfficialPage>();
  final detail = ServiceRequest<OfficialArticle>();
  OfficialFeed feed;
  OfficialItem? selected;
  List<OfficialItem> saved = [];
  bool disposed = false, saving = false;
  String? bookmarkError;
  int _generation = 0, _selection = 0;
  bool _retryMore = false;
  OfficialController({
    OfficialWeb? web,
    OfficialStore? store,
    this.feed = OfficialFeed.notices,
  }) : web = web ?? OfficialWeb(),
       store = store ?? OfficialStore() {
    list.addListener(notifyListeners);
    detail.addListener(notifyListeners);
  }
  Future<void> init({OfficialItem? initialItem}) async {
    saved = await store.bookmarks();
    if (disposed) return;
    notifyListeners();
    await change(feed, initialItem: initialItem);
  }

  Future<void> change(OfficialFeed next, {OfficialItem? initialItem}) async {
    final generation = ++_generation;
    feed = next;
    closeDetail();
    list.invalidate();
    final cached = await store.load(next);
    if (disposed || generation != _generation) return;
    if (cached != null) list.restore(cached.$1, cached.$2);
    await Future.wait([
      refresh(),
      if (initialItem != null) choose(initialItem),
    ]);
  }

  Future<void> refresh({bool more = false}) async {
    if (list.busy) return;
    final scope = feed, old = list.value;
    final generation = _generation;
    if (more && old?.next == null) return;
    _retryMore = more;
    await list.run(() async {
      final result = await web.list(scope, next: more ? old!.next : null);
      final items = more ? [...old!.items, ...result.items] : result.items;
      final unique = <String, OfficialItem>{
        for (final item in items) item.url: item,
      };
      if (more && unique.length == old!.items.length) {
        throw ApiException('官网未返回新的条目，请重试或打开原网页');
      }
      final page = OfficialPage(unique.values.toList(), result.next);
      if (disposed || generation != _generation) throw ApiException('查询已切换');
      await store.save(scope, page);
      return page;
    });
  }

  Future<void> retry() => refresh(more: _retryMore);

  Future<void> choose(OfficialItem item) async {
    selected = item;
    final selection = ++_selection;
    detail.invalidate();
    final cached = await store.article(item.url);
    if (disposed || selection != _selection) return;
    if (cached != null) detail.restore(cached, null);
    await detail.run(() async {
      final article = await web.article(item.url);
      if (disposed || selection != _selection) throw ApiException('条目已切换');
      await store.saveArticle(item.url, article);
      return article;
    });
  }

  void closeDetail() {
    _selection++;
    selected = null;
    detail.invalidate();
    notifyListeners();
  }

  bool isSaved(OfficialItem item) => saved.any((e) => e.url == item.url);
  Future<void> toggleSaved(OfficialItem item) async {
    if (saving || disposed) return;
    saving = true;
    bookmarkError = null;
    final next = [...saved];
    if (isSaved(item)) {
      next.removeWhere((e) => e.url == item.url);
    } else {
      next.add(item);
    }
    try {
      await store.saveBookmarks(next);
      if (!disposed) {
        saved = next;
        notifyListeners();
      }
    } catch (_) {
      if (!disposed) {
        bookmarkError = '收藏未保存，请稍后重试';
        notifyListeners();
      }
    } finally {
      saving = false;
    }
  }

  @override
  void dispose() {
    disposed = true;
    _generation++;
    _selection++;
    list.dispose();
    detail.dispose();
    web.close();
    super.dispose();
  }
}

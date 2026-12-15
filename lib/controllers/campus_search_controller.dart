import 'package:flutter/foundation.dart';

import '../models/official_services.dart';
import '../services/official_store.dart';
import '../services/official_web.dart';

/// 官方搜索仅索引已缓存及本次读取的栏目，不冒充官网全站搜索。
class CampusSearchController extends ChangeNotifier {
  final OfficialStore store;
  final OfficialWeb web;
  CampusSearchController({OfficialStore? store, OfficialWeb? web})
    : store = store ?? OfficialStore(),
      web = web ?? OfficialWeb();
  final pages = <OfficialFeed, OfficialPage>{};
  final updatedAt = <OfficialFeed, int>{};
  final errors = <OfficialFeed, String>{};
  bool busy = false, _disposed = false;
  Iterable<OfficialItem> get items => {
    for (final p in pages.values)
      for (final i in p.items) i.url: i,
  }.values;

  Future<void> init() async {
    final cached = await Future.wait([
      for (final f in OfficialFeed.values) store.load(f),
    ]);
    final saved = await store.bookmarks();
    if (_disposed) return;
    for (var i = 0; i < cached.length; i++) {
      final f = OfficialFeed.values[i], value = cached[i];
      if (value != null) {
        pages[f] = value.$1;
        updatedAt[f] = value.$2;
      }
    }
    for (final f in OfficialFeed.values) {
      final old = pages[f];
      pages[f] = OfficialPage(
        {
          for (final i in [...?old?.items, ...saved.where((i) => i.feed == f)])
            i.url: i,
        }.values.toList(),
        old?.next,
      );
    }
    notifyListeners();
  }

  Future<void> refresh({OfficialFeed? more}) async {
    if (busy || _disposed) return;
    if (more != null && pages[more]?.next == null) return;
    busy = true;
    notifyListeners();
    await Future.wait([
      for (final feed in more == null ? OfficialFeed.values : [more])
        _fetch(feed, more != null),
    ]);
    if (_disposed) return;
    busy = false;
    notifyListeners();
  }

  Future<void> _fetch(OfficialFeed feed, bool more) async {
    try {
      final old = pages[feed];
      final result = await web.list(feed, next: more ? old?.next : null);
      if (_disposed) return;
      final page = OfficialPage(
        {
          for (final i in [if (more) ...?old?.items, ...result.items]) i.url: i,
        }.values.toList(),
        result.next,
      );
      if (more && page.items.length == old?.items.length) {
        throw StateError('No new entries');
      }
      await store.save(feed, page);
      if (_disposed) return;
      pages[feed] = page;
      updatedAt[feed] = DateTime.now().millisecondsSinceEpoch;
      errors.remove(feed);
    } catch (_) {
      if (!_disposed) errors[feed] = '${feed.label}未更新，保留已有内容';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    web.close();
    super.dispose();
  }
}

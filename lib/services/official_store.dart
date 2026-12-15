import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/official_services.dart';

class OfficialStore {
  Future<(OfficialPage, int)?> load(OfficialFeed feed) async {
    try {
      final prefs = await SharedPreferences.getInstance(),
          raw = prefs.getString('official_feed_${feed.name}');
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final items = (data['items'] as List)
          .map(
            (e) => OfficialItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      if (items.any((item) => item.feed != feed)) return null;
      return (OfficialPage(items, data['next'] as String?), data['at'] as int);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(OfficialFeed feed, OfficialPage page) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'official_feed_${feed.name}',
      jsonEncode({
        'items': page.items.map((e) => e.toJson()).toList(),
        'next': page.next,
        'at': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  Future<List<OfficialItem>> bookmarks() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        'official_bookmarks',
      );
      return raw == null
          ? []
          : (jsonDecode(raw) as List)
                .map(
                  (e) => OfficialItem.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveBookmarks(List<OfficialItem> items) async =>
      (await SharedPreferences.getInstance()).setString(
        'official_bookmarks',
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
  Future<OfficialArticle?> article(String url) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        'official_article_$url',
      );
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return OfficialArticle(
        data['text'] as String,
        List<String>.from(data['images'] as List),
        Map<String, String>.from(data['links'] as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveArticle(String url, OfficialArticle article) async {
    await (await SharedPreferences.getInstance()).setString(
      'official_article_$url',
      jsonEncode({
        'text': article.text,
        'images': article.images,
        'links': article.links,
      }),
    );
  }
}

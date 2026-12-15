import 'package:html/parser.dart' as html;

import 'models.dart';

enum OfficialFeed {
  notices('教学通知', 'https://bksy.hzau.edu.cn/jgsz/tzgg.htm'),
  events('近期活动', 'https://www.hzau.edu.cn/'),
  guides('办事指南', 'https://bksy.hzau.edu.cn/xsfw/xssw/xwzn.htm');

  final String label, url;
  const OfficialFeed(this.label, this.url);
}

String? officialUrl(String raw, String base, {bool articleOnly = false}) {
  final uri = Uri.tryParse(base)?.resolve(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      !{'www.hzau.edu.cn', 'bksy.hzau.edu.cn'}.contains(uri.host) ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  if (articleOnly && !RegExp(r'^/info/\d+/\d+\.htm$').hasMatch(uri.path)) {
    return null;
  }
  return uri.toString();
}

String compactText(String? text) =>
    (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

class OfficialItem {
  final String title, url, published, time, place;
  final OfficialFeed feed;
  const OfficialItem({
    required this.title,
    required this.url,
    required this.feed,
    this.published = '',
    this.time = '',
    this.place = '',
  });
  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'feed': feed.name,
    'published': published,
    'time': time,
    'place': place,
  };
  factory OfficialItem.fromJson(Map<String, dynamic> row) {
    final feed = OfficialFeed.values
        .where((f) => f.name == row['feed'])
        .firstOrNull;
    final url = row['url'] is String
        ? officialUrl(row['url'], OfficialFeed.events.url, articleOnly: true)
        : null;
    if (feed == null ||
        url == null ||
        row['title'] is! String ||
        (row['title'] as String).trim().isEmpty) {
      throw const FormatException('Invalid official item');
    }
    String field(String key) => row[key] is String ? row[key] as String : '';
    return OfficialItem(
      title: field('title'),
      url: url,
      feed: feed,
      published: field('published'),
      time: field('time'),
      place: field('place'),
    );
  }
}

class OfficialPage {
  final List<OfficialItem> items;
  final String? next;
  const OfficialPage(this.items, this.next);
}

OfficialPage parseOfficialList(
  String source,
  OfficialFeed feed,
  String pageUrl,
) {
  final doc = html.parse(source), seen = <String>{}, items = <OfficialItem>[];
  final links = feed == OfficialFeed.events
      ? doc.querySelectorAll('.list1w .swiper-slide a[href]')
      : doc.querySelectorAll('a[href]');
  for (final link in links) {
    final heading = feed == OfficialFeed.events
        ? link.querySelector('h3')
        : link.querySelector('h4.title, .title');
    if (heading == null) continue;
    final title = compactText(heading.text),
        url = officialUrl(
          link.attributes['href'] ?? '',
          pageUrl,
          articleOnly: true,
        );
    if (url == null || title.isEmpty || !seen.add(url)) continue;
    final ym = compactText(link.querySelector('.date em')?.text),
        day = compactText(link.querySelector('.date span')?.text);
    final date =
        RegExp(r'^\d{4}/\d{2}$').hasMatch(ym) &&
            RegExp(r'^\d{1,2}$').hasMatch(day)
        ? '${ym.replaceAll('/', '-')}-${day.padLeft(2, '0')}'
        : '';
    items.add(
      OfficialItem(
        title: title,
        url: url,
        feed: feed,
        published: date,
        time: compactText(link.querySelector('.h51')?.text),
        place: compactText(link.querySelector('.h52')?.text),
      ),
    );
  }
  if (items.isEmpty) throw ApiException('官网页面暂时无法解析，可重试或打开官方网页');
  final rawNext = doc.querySelector('.p_next a[href]')?.attributes['href'];
  final next = rawNext == null ? null : officialUrl(rawNext, pageUrl);
  return OfficialPage(items, feed == OfficialFeed.events ? null : next);
}

class OfficialArticle {
  final String text;
  final List<String> images;
  final Map<String, String> links;
  const OfficialArticle(this.text, this.images, this.links);
}

OfficialArticle parseOfficialArticle(String source, String url) {
  final doc = html.parse(source),
      body = doc.querySelector('.v_news_content, #vsb_content, #vsb_content_2');
  if (body == null) throw ApiException('正文暂时无法解析，请打开原网页查看附件及完整内容');
  for (final node in body.querySelectorAll('script,style,iframe')) {
    node.remove();
  }
  final images = <String>[];
  for (final image in body.querySelectorAll('img[src]')) {
    final address = officialUrl(image.attributes['src']!, url);
    if (address != null && !images.contains(address)) images.add(address);
  }
  final links = <String, String>{};
  for (final link in body.querySelectorAll('a[href]')) {
    final address = officialUrl(link.attributes['href']!, url);
    if (address != null) {
      links[address] = compactText(link.text).isEmpty
          ? '打开附件或链接'
          : compactText(link.text);
    }
  }
  for (final br in body.querySelectorAll('br')) {
    br.replaceWith(html.parseFragment('\n'));
  }
  final paragraphs = body.querySelectorAll('p, h1, h2, h3, li, tr');
  final text = paragraphs.isEmpty
      ? body.text.trim()
      : paragraphs
            .map((p) => p.text.trim())
            .where((p) => p.isNotEmpty)
            .join('\n\n');
  return OfficialArticle(text, images, links);
}

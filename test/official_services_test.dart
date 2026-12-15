import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/official_services.dart';
import 'package:shishan_campus/services/official_web.dart';
import 'package:shishan_campus/services/official_store.dart';
import 'package:shishan_campus/services/official_reminder.dart';
import 'package:shishan_campus/controllers/official_controller.dart';

const notice = OfficialItem(
  title: '通知一',
  url: 'https://bksy.hzau.edu.cn/info/1006/1.htm',
  feed: OfficialFeed.notices,
  published: '2026-11-11',
);
const event = OfficialItem(
  title: '活动一',
  url: 'https://www.hzau.edu.cn/info/1038/2.htm',
  feed: OfficialFeed.events,
  time: '11月15日19:00',
  place: '报告厅',
);

class FakeWeb extends OfficialWeb {
  bool fail = false;
  Completer<OfficialPage>? delayed;
  @override
  Future<OfficialPage> list(OfficialFeed feed, {String? next}) async {
    if (fail) throw ApiException('offline');
    if (feed == OfficialFeed.notices && delayed != null) return delayed!.future;
    return OfficialPage([feed == OfficialFeed.events ? event : notice], null);
  }

  @override
  Future<OfficialArticle> article(String url) async {
    if (fail) throw ApiException('offline');
    return const OfficialArticle('原文内容', [], {});
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('official page structure parses without confusing publish date and event time', () {
    final notices = parseOfficialList(
      File('test/fixtures/official/notices.html').readAsStringSync(),
      OfficialFeed.notices,
      OfficialFeed.notices.url,
    );
    expect(notices.items.length, 18);
    expect(notices.items.first.published, '2026-11-11');
    expect(notices.items.first.time, '');
    expect(notices.next, 'https://bksy.hzau.edu.cn/jgsz/tzgg/11.htm');
    final events = parseOfficialList(
      File('test/fixtures/official/events.html').readAsStringSync(),
      OfficialFeed.events,
      OfficialFeed.events.url,
    );
    expect(events.items.length, 8);
    expect(events.items.first.published, '');
    expect(events.items.first.time, '11月15日19:00');
    expect(events.items.first.place, contains('报告厅'));
    expect(events.next, null);
    expect(
      () => parseOfficialList(
        '<html>captcha</html>',
        OfficialFeed.notices,
        OfficialFeed.notices.url,
      ),
      throwsA(isA<ApiException>()),
    );
  });
  test(
    'official links reject off-domain, credentials and non-HTTPS articles',
    () {
      expect(officialUrl('javascript:bad()', OfficialFeed.events.url), null);
      expect(
        officialUrl(
          'https://www.hzau.edu.cn.evil.test/info/1/2.htm',
          OfficialFeed.events.url,
        ),
        null,
      );
      expect(
        officialUrl(
          'http://www.hzau.edu.cn/info/1/2.htm',
          OfficialFeed.events.url,
        ),
        null,
      );
      expect(
        officialUrl(
          'https://a@www.hzau.edu.cn/info/1/2.htm',
          OfficialFeed.events.url,
        ),
        null,
      );
      expect(OfficialItem.fromJson(notice.toJson()).title, notice.title);
      expect(
        () => OfficialItem.fromJson({
          ...notice.toJson(),
          'url': 'https://example.com/',
        }),
        throwsFormatException,
      );
    },
  );
  test('article supports poster-only content, paragraphs, image URLs and attachments', () {
    final article = parseOfficialArticle(
      '<div class="v_news_content"><p>第一段</p><p>第二段<br>换行</p><img src="../../__local/a.png"><a href="/system/_content/download.jsp?id=1">附件</a><script>bad()</script></div>',
      notice.url,
    );
    expect(article.text, contains('第一段\n\n第二段'));
    expect(article.text, isNot(contains('bad()')));
    expect(article.images.single, 'https://bksy.hzau.edu.cn/__local/a.png');
    expect(article.links.values.single, '附件');
    expect(
      parseOfficialArticle(
        '<div class="v_news_content"><img src="/a.png"></div>',
        notice.url,
      ).text,
      '',
    );
    expect(
      () => parseOfficialArticle('<html>unavailable</html>', notice.url),
      throwsA(isA<ApiException>()),
    );
  });
  test('official GET sends no account data, rejects redirects and unexpected targets', () async {
    final web = OfficialWeb(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.body, '');
        expect(request.headers['User-Agent'], contains('Mozilla'));
        return http.Response('redirect', 302);
      }),
    );
    await expectLater(
      web.read(OfficialFeed.events.url),
      throwsA(isA<ApiException>()),
    );
    await expectLater(web.read('https://example.com/'), throwsArgumentError);
    await expectLater(
      web.list(OfficialFeed.notices, next: 'https://www.hzau.edu.cn/'),
      throwsArgumentError,
    );
    web.close();
  });
  test('bookmarks and public content persist; corrupt caches fall back safely', () async {
    final store = OfficialStore();
    await store.saveBookmarks([notice]);
    expect((await store.bookmarks()).single.url, notice.url);
    await store.save(OfficialFeed.notices, const OfficialPage([notice], null));
    expect(
      (await store.load(OfficialFeed.notices))!.$1.items.single.title,
      notice.title,
    );
    await store.saveArticle(notice.url, const OfficialArticle('离线正文', [], {}));
    expect((await store.article(notice.url))!.text, '离线正文');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('official_feed_notices', 'broken');
    expect(await store.load(OfficialFeed.notices), null);
  });
  test(
    'late list responses cannot replace current view or overwrite public cache',
    () async {
      final web = FakeWeb()..delayed = Completer<OfficialPage>();
      final controller = OfficialController(web: web);
      final first = controller.init();
      await Future<void>.delayed(Duration.zero);
      await controller.change(OfficialFeed.events);
      web.delayed!.complete(const OfficialPage([notice], null));
      await first;
      expect(controller.feed, OfficialFeed.events);
      expect(controller.list.value!.items.single.title, event.title);
      expect(await controller.store.load(OfficialFeed.notices), null);
      controller.dispose();
    },
  );
  test('offline lists and article retain cache and expose refresh failure separately', () async {
    final web = FakeWeb(), c = OfficialController(web: FakeWeb());
    await c.init();
    await c.choose(notice);
    await c.toggleSaved(notice);
    c.dispose();
    web.fail = true;
    final offline = OfficialController(web: web);
    await offline.init();
    expect(offline.list.value!.items.single.title, notice.title);
    expect(offline.list.error, 'offline');
    expect(offline.saved.single.url, notice.url);
    await offline.choose(notice);
    expect(offline.detail.value!.text, '原文内容');
    expect(offline.detail.error, 'offline');
    offline.dispose();
  });
  test(
    'calendar reminder uses confirmed time, UTC, escaped fields and alarm',
    () {
      final text = officialReminderIcs(
        event,
        DateTime.utc(2026, 11, 15, 11),
        DateTime.utc(2026, 11, 15, 12),
      );
      expect(text, contains('DTSTART:20261115T110000Z'));
      expect(text, contains('DTEND:20261115T120000Z'));
      expect(text, contains('TRIGGER:-PT15M'));
      expect(text, contains(event.url));
      expect(
        () => officialReminderIcs(event, DateTime(2026), DateTime(2025)),
        throwsArgumentError,
      );
    },
  );
}

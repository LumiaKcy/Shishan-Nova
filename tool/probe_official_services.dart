// Public pages only: no credentials, browser cookies or local accounts.
import 'dart:io';

import 'package:shishan_campus/models/official_services.dart';
import 'package:shishan_campus/services/official_web.dart';

Future<void> main(List<String> args) async {
  final web = OfficialWeb();
  try {
    for (final feed in OfficialFeed.values) {
      try {
        final page = await web.list(feed);
        stdout.writeln(
          '${feed.name}: ${page.items.length} entries; next=${page.next != null}',
        );
        if (page.items.isNotEmpty) {
          final first = page.items.first;
          stdout.writeln(
            'sample: ${first.title}; published=${first.published}; eventTime=${first.time}; place=${first.place}',
          );
          try {
            final article = await web.article(first.url);
            stdout.writeln(
              'article: ${article.text.length} chars, ${article.images.length} images, ${article.links.length} links',
            );
          } catch (e) {
            stdout.writeln('article unavailable: $e');
          }
        }
      } catch (e) {
        stdout.writeln('${feed.name} unavailable: $e');
      }
    }
  } finally {
    web.close();
  }
}

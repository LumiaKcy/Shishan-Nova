import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import '../models/official_services.dart';

class OfficialWeb {
  final http.Client client;
  OfficialWeb({http.Client? client}) : client = client ?? http.Client();
  Future<String> read(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        officialUrl(url, url) == null ||
        !(uri.path == '/' || uri.path.endsWith('.htm'))) {
      throw ArgumentError('Invalid official page');
    }
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll({
        'User-Agent': 'Mozilla/5.0 ShishanCampus Android',
        'Accept': 'text/html',
      });
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw ApiException(
          '官网暂时无法访问（HTTP ${response.statusCode}），可稍后重试或在浏览器中打开',
        );
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        bytes.addAll(chunk);
        if (bytes.length > 3 * 1024 * 1024) {
          throw ApiException('官网页面过大，请打开原网页查看');
        }
      }
      return utf8.decode(bytes);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('连接学校官网未完成，请检查网络后重试');
    }
  }

  Future<OfficialPage> list(OfficialFeed feed, {String? next}) async {
    final url = next ?? feed.url;
    if (next != null &&
        (Uri.parse(next).host != Uri.parse(feed.url).host ||
            !Uri.parse(next).path.startsWith(
              Uri.parse(feed.url).path.replaceFirst('.htm', '/'),
            ))) {
      throw ArgumentError('Invalid next page');
    }
    return parseOfficialList(await read(url), feed, url);
  }

  Future<OfficialArticle> article(String url) async {
    if (officialUrl(url, url, articleOnly: true) == null) {
      throw ArgumentError('Invalid article');
    }
    return parseOfficialArticle(await read(url), url);
  }

  void close() => client.close();
}

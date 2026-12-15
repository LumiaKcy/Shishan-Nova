import 'dart:convert';

import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../models/library_clubs.dart';
import '../models/models.dart';

class OfficialClubs {
  static const reviewUrl = 'https://tw.hzau.edu.cn/info/1131/22721.htm';
  static const activitiesUrl = 'https://tw.hzau.edu.cn/bfst.htm';

  final http.Client? client;
  const OfficialClubs({this.client});

  Future<List<CampusClub>> load() async {
    final response =
        await (client?.get(Uri.parse(reviewUrl)) ??
                http.get(Uri.parse(reviewUrl)))
            .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException('校团委社团公示暂时无法读取');
    }
    return parse(utf8.decode(response.bodyBytes));
  }

  static List<CampusClub> parse(String source) {
    final page = html.parse(source);
    final heading = page.querySelector('title')?.text ?? '';
    final year =
        RegExp(r'学生社团\s*(\d{4})\s*年度').firstMatch(heading)?.group(1) ??
        page
            .querySelectorAll('h1,h2,h3,h4')
            .map((node) => node.text)
            .map(
              (text) =>
                  RegExp(r'学生社团\s*(\d{4})\s*年度').firstMatch(text)?.group(1),
            )
            .whereType<String>()
            .firstOrNull;
    if (year == null) throw ApiException('未找到校团委年度社团公示');
    for (final table in page.querySelectorAll('table')) {
      final rows = table
          .querySelectorAll('tr')
          .map(
            (row) => row.children
                .map((cell) => cell.text.replaceAll(RegExp(r'\s+'), ' ').trim())
                .toList(),
          )
          .toList();
      if (rows.isEmpty || rows.first.join('|') != '序号|社团名称|分数|等级') continue;
      final clubs = <CampusClub>[];
      final ids = <int>{};
      for (final row in rows.skip(1)) {
        final id = row.length == 4 ? int.tryParse(row[0]) : null;
        if (id == null || id < 1 || row[1].isEmpty || !ids.add(id)) {
          throw ApiException('社团公示的名单格式已变更');
        }
        if (row[3] == '拟注销') continue;
        if (!const {'A', 'B', 'C'}.contains(row[3])) {
          throw ApiException('社团公示的审查等级已变更');
        }
        clubs.add(
          CampusClub(
            id: id,
            name: row[1],
            reviewYear: year,
            reviewGrade: row[3],
          ),
        );
      }
      if (clubs.isNotEmpty) return List.unmodifiable(clubs);
    }
    throw ApiException('未找到完整的社团公示名单');
  }
}

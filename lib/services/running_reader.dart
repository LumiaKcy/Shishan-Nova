import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart' as html;

import '../models/direct_running.dart';

class RunningReader {
  static const channel = MethodChannel('dev.shishan.campus/running');

  static Future<Map<String, dynamic>?> read(
    RunningQuery q,
    String? account,
    bool Function() active,
  ) async {
    if (!q.valid || !active()) return null;
    final elapsed = Stopwatch()..start();
    try {
      final source = await channel
          .invokeMethod<String>('summary')
          .timeout(const Duration(seconds: 14));
      if (source == null || !active()) return null;
      final student = account ?? _profileId(html.parse(source));
      if (student == null) return null;
      return await parse(source, q, student, (page) async {
        if (!active() || elapsed.elapsed.inSeconds >= 24) {
          throw const FormatException();
        }
        final raw = await channel
            .invokeMethod<String>('attendance', {
              'studentId': student,
              'date': q.date,
              'term': q.yearTerm,
              'page': page,
            })
            .timeout(const Duration(seconds: 8));
        return jsonDecode(raw!) as Map<String, dynamic>;
      });
    } catch (_) {
      return null;
    }
  }

  static String? _profileId(Document doc) {
    for (final row in doc.querySelectorAll('table tr')) {
      final cells = row.children;
      for (var i = 0; i + 1 < cells.length; i++) {
        if (cells[i].text.trim() == '学号') return cells[i + 1].text.trim();
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>> parse(
    String source,
    RunningQuery q,
    String account,
    Future<Map<String, dynamic>> Function(int) fetch,
  ) async {
    final doc = html.parse(source);
    if (!q.valid || doc.querySelector('input[type=password]') != null) {
      throw const FormatException();
    }
    final fields = <String, String>{};
    final terms = <Map<String, dynamic>>[];
    for (final table in doc.querySelectorAll('table')) {
      final rows = table
          .querySelectorAll('tr')
          .where((r) => r.parent == table || r.parent?.parent == table)
          .map(
            (r) => r.children
                .where((c) => c.localName == 'td' || c.localName == 'th')
                .map((c) => c.text.trim().replaceAll(RegExp(r'\s+'), ' '))
                .toList(),
          )
          .toList();
      if (rows.isEmpty) continue;
      if (rows.first.contains('学号')) {
        for (final row in rows) {
          for (var i = 0; i + 1 < row.length; i += 2) {
            fields[row[i]] = row[i + 1];
          }
        }
      } else if (rows.first.join('|') == '学年|学期|环湖跑(801)/次') {
        for (final row in rows.skip(1)) {
          if (row.length != 3) throw const FormatException();
          terms.add({
            'year': row[0],
            'semester': int.parse(row[1]),
            'count': row[2].replaceAll(RegExp(r'\(?\s*查看明细\s*\)?'), '').trim(),
          });
        }
      }
    }
    if (fields['学号'] != account ||
        !RegExp(r'^\d{5,20}$').hasMatch(account) ||
        terms.isEmpty ||
        terms.length > 80) {
      throw const FormatException();
    }
    for (final term in terms) {
      DirectRunTerm.fromJson(term);
    }
    final rows = <dynamic>[];
    int? total, property;
    String? kind;
    for (var page = 1; page <= 10; page++) {
      final data = await fetch(page);
      final count = int.parse('${data['count']}');
      final type = data['infoType'] == 'app' ? 'app' : 'attendance';
      final prop = data['infoProperty'] == null
          ? null
          : int.parse('${data['infoProperty']}');
      final list = data['infoList'] == '' ? [] : data['infoList'];
      if ('${data['status']}' != '1' ||
          count < 0 ||
          list is! List ||
          list.length > 20 ||
          (total != null &&
              (total != count || property != prop || kind != type))) {
        throw const FormatException();
      }
      total = count;
      property = prop;
      kind = type;
      rows.addAll(list);
      if (rows.length >= total || rows.length >= 200) break;
      if (list.isEmpty) throw const FormatException();
    }
    return DirectRunningReport.parse(
      {
        'studentId': account,
        'name': fields['姓名'],
        'college': fields['学院'],
        'className': fields['行政班'],
        'terms': terms,
        'day': {
          ...q.toJson(),
          'kind': kind,
          'property': property,
          'total': total,
          'rows': rows,
        },
      },
      account,
      expected: q,
    ).toJson();
  }
}

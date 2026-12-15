import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/models.dart';
import '../models/official_timetable.dart';
import 'official_academic_reader.dart';
import 'official_timetable_reader.dart';

typedef AcademicJson = Map<String, dynamic>;

class AcademicQuery {
  static const channel = MethodChannel('dev.shishan.campus/academic');
  static Future<AcademicJson?> read(
    OfficialAcademicPage? page,
    Term term,
    String? account,
    bool Function() active,
  ) async {
    final elapsed = Stopwatch()..start();
    Future<AcademicJson> fetch(int number) async {
      if (!active() || elapsed.elapsed.inSeconds >= 20) {
        throw const FormatException();
      }
      final source = await channel
          .invokeMethod<String>('query', {
            ...term.toJson(),
            'kind': page?.name ?? 'timetable',
            'page': number,
          })
          .timeout(const Duration(seconds: 13));
      if (source == null || !active()) throw const FormatException();
      return jsonDecode(source) as AcademicJson;
    }

    try {
      if (page == null) return timetable(await fetch(1), term, account);
      return await grid(page, term, account, fetch);
    } catch (_) {
      return null;
    }
  }

  static String _text(dynamic v) {
    if (v == null) return '';
    if (v is! String && v is! num) throw const FormatException();
    return v.toString().trim();
  }

  static Future<AcademicJson> grid(
    OfficialAcademicPage page,
    Term term,
    String? account,
    Future<AcademicJson> Function(int) fetch,
  ) async {
    final score = page == OfficialAcademicPage.scores;
    final keys = score
        ? ['xh', 'xnmmc', 'xqmmc', 'kcmc', 'cj', 'xf', 'jd', 'kcxzmc', 'cjsfzf']
        : [
            'xh',
            'xnmc',
            'xqmmc',
            'kcmc',
            'ksmc',
            'kssj',
            'cdmc',
            'zwh',
            'xm',
            'bj',
          ];
    final rows = <AcademicJson>[];
    final seen = <String>{};
    int? total;
    for (var i = 1; i <= 50; i++) {
      final data = await fetch(i);
      final list = data['items'];
      final count = int.parse(_text(data['totalResult']));
      // A complete empty first page is a terminal result, not a session failure.
      if (score &&
          i == 1 &&
          count == 0 &&
          list is List &&
          list.isEmpty &&
          const ['0', '1', ''].contains(_text(data['currentPage'])) &&
          data['error'] == null &&
          data['success'] != false &&
          (data['code'] == null ||
              const ['0', '200'].contains(_text(data['code'])))) {
        return {...term.toJson(), 'noScores': true};
      }
      if (list is! List ||
          list.isEmpty ||
          list.length > 100 ||
          count < 1 ||
          count > 5000 ||
          (total != null && total != count) ||
          int.parse(_text(data['currentPage'])) != i) {
        throw const FormatException();
      }
      total = count;
      if (!seen.add(jsonEncode(list))) throw const FormatException();
      for (final raw in list) {
        final r = raw as AcademicJson;
        final row = {for (final k in keys) k: _text(r[k])};
        if (row.values.any((v) => v.contains(RegExp('<[^>]+>'))) ||
            (account != null && row['xh'] != account) ||
            (score && !r.containsKey('xf'))) {
          throw const FormatException();
        }
        rows.add(row);
      }
      if (rows.length >= count) break;
    }
    if (rows.length != total) throw const FormatException();
    final root = {
      'studentId': rows.first['xh'],
      ...term.toJson(),
      'complete': true,
      'rows': rows,
    };
    if (score) {
      if (page.parseScores(root, term, account).isEmpty) {
        throw const FormatException();
      }
    } else {
      page.parseExams(root, term, account, 0);
    }
    return root;
  }

  static AcademicJson timetable(AcademicJson data, Term term, String? account) {
    final info = data['xsxx'] as AcademicJson;
    if (_text(info['XNM']) != '${term.year}' ||
        _text(info['XQM']) != (term.semester == 1 ? '3' : '12') ||
        [false, 0, '0'].contains(data['xkkg'])) {
      throw const FormatException();
    }
    final courses = <AcademicJson>[], other = <AcademicJson>[];
    for (final key in ['kbList', 'sjkList', 'jxhjkcList']) {
      final list = data[key] ?? const [];
      if (list is! List || list.length > 2000) throw const FormatException();
      for (final row in list) {
        String field(String k) =>
            _text(row[k]).replaceAll(RegExp('<[^>]*>'), '').trim();
        final details = [
          field('qtkcgs'),
          field('sjkcgs'),
          field('jxhjkcgs'),
        ].firstWhere((t) => t.isNotEmpty, orElse: () => '');
        final name = field('kcmc').isNotEmpty
            ? field('kcmc')
            : details.split(RegExp('[◇☆○□△]')).first.trim();
        final credit = field('xf').isEmpty ? null : double.parse(field('xf'));
        final room = [
          field('xqmc'),
          field('cdmc'),
        ].where((s) => s.isNotEmpty).join(' ');
        if (key != 'kbList') {
          other.add(
            UnscheduledCourse(
              name: name,
              teacher: field('xm'),
              courseCode: field('kch'),
              credit: credit,
              assessment: field('khfsmc'),
              details: details,
              room: room,
            ).toJson(),
          );
          continue;
        }
        final slots = RegExp(r'^(\d+)(?:-(\d+))?节?$')
            .firstMatch(field('jcs').isEmpty ? field('jc') : field('jcs'))!;
        final start = int.parse(slots[1]!);
        courses.add(
          Course(
            name: name,
            teacher: field('xm'),
            room: room,
            assessment: field('khfsmc'),
            courseCode: field('kch'),
            credit: credit,
            day: int.parse(field('xqj')),
            start: start,
            length: int.parse(slots[2] ?? slots[1]!) - start + 1,
            weeks: OfficialTimetableReader.parseWeeks(field('zcd')),
          ).toJson(),
        );
      }
    }
    final root = {
      'studentId': _text(info['XH']),
      ...term.toJson(),
      'complete': true,
      'courses': courses,
      'unscheduled': other,
    };
    OfficialTimetable.parse(root, term, account);
    return root;
  }
}

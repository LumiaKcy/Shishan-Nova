import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/campus_services.dart';
import '../models/models.dart';

class OfficialCourseSearch {
  static const pageUrl =
      'http://byjxyt.hzau.edu.cn/jxzxjhgl/kcapjsgl_cxKcapjsxxIndex.html';
  static final _endpoint = Uri.parse('$pageUrl?doType=query');
  final http.Client? client;

  const OfficialCourseSearch({this.client});

  Future<List<RubCourse>> search(String keyword, Term term) async {
    if (keyword.trim().isEmpty || keyword.length > 120) {
      throw ApiException('请输入 120 字以内的课程名称或课程号');
    }
    if (term.semester != 1 && term.semester != 2) {
      throw ApiException('请选择第一或第二学期');
    }
    final body = {
      'xnm': '${term.year}',
      'xqm': term.semester == 1 ? '3' : '12',
      'kch': keyword,
      'queryModel.currentPage': '1',
      'queryModel.showCount': '100',
    };
    const headers = {
      'X-Requested-With': 'XMLHttpRequest',
      'Accept': 'application/json',
    };
    final response =
        await (client?.post(_endpoint, headers: headers, body: body) ??
                http.post(_endpoint, headers: headers, body: body))
            .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ApiException('学校课程查询暂时无法连接');
    }
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException('学校未返回课程查询结果，请稍后重试');
    }
    if (data is! Map<String, dynamic> ||
        data['items'] is! List ||
        data['currentPage'] != 1 ||
        data['totalResult'] is! int) {
      throw ApiException('学校课程结果格式已变更');
    }
    final rows = data['items'] as List;
    if (rows.isEmpty && data['totalResult'] != 0) {
      throw ApiException('学校课程列表未完整返回');
    }
    return List.unmodifiable(
      rows.map((item) => parseCourse(serviceObject(item), term)),
    );
  }

  static RubCourse parseCourse(Map<String, dynamic> row, Term term) {
    String field(String key) => serviceText(row, key);
    final name = field('kcmc');
    final code = field('kh');
    if (name.isEmpty ||
        code.isEmpty ||
        field('xnm') != '${term.year}' ||
        field('xq') != '${term.semester}') {
      throw ApiException('学校返回的课程或学期不匹配，请重试');
    }
    final teacher = field('js');
    final location = field('dd');
    final schedule = field('kcap');
    final parts = schedule.split('|');
    final slots = parts.first.split(RegExp(r'[;；]'));
    final rooms = parts.length == 2
        ? parts.last.split(RegExp(r'[;；]'))
        : const <String>[];
    final arrangements = <RubArrangement>[];
    final pattern = RegExp(
      r'^星期([一二三四五六日天])\s*第\s*(\d+)(?:\s*[-至–]\s*(\d+))?\s*节\s*\{([^}]*)\}$',
    );
    for (var i = 0; i < slots.length; i++) {
      final match = pattern.firstMatch(slots[i].trim());
      if (match == null) continue;
      final day = '一二三四五六日天'.indexOf(match.group(1)!) + 1;
      final start = int.parse(match.group(2)!);
      final end = int.tryParse(match.group(3) ?? '') ?? start;
      if (start < 1 || end > 12 || end < start) continue;
      final room = rooms.length == slots.length ? rooms[i].trim() : '';
      arrangements.add(
        RubArrangement(
          name,
          teacher,
          room,
          match.group(4)!.trim(),
          day == 8 ? 7 : day,
          start,
          end - start + 1,
        ),
      );
    }
    final first = arrangements.firstOrNull;
    return RubCourse(
      code: code,
      name: name,
      teacher: teacher,
      classroom: field('jxbzc'),
      room: location,
      weeks: first?.weeks ?? '',
      weekday: first?.day?.toString() ?? '',
      time: first == null
          ? ''
          : '第 ${first.period}–${first.period! + first.length! - 1} 节',
      year: '${term.year}',
      semester: '${term.semester}',
      arrangements: List.unmodifiable(arrangements),
      sourceSchedule:
          slots.any((part) => part.trim().isNotEmpty) &&
              arrangements.length != slots.length
          ? schedule
          : '',
    );
  }
}

import 'models.dart';

String _text(Map<String, dynamic> r, String k) {
  final v = r[k];
  if (v == null) return '';
  if (v is! String && v is! num) throw ApiException('跑步记录字段格式变化，请核对官方页面');
  return v.toString().trim();
}

bool _validTerm(String y, int s) {
  final p = y.split('-').map(int.tryParse).toList();
  return RegExp(r'^20\d\d-20\d\d$').hasMatch(y) &&
      p.length == 2 &&
      p[1] == p[0]! + 1 &&
      {1, 2}.contains(s);
}

class RunningQuery {
  final int year, semester;
  final String date;
  const RunningQuery(this.year, this.semester, this.date);
  bool get valid {
    final d = DateTime.tryParse(date);
    return year >= 2000 &&
        year < 2100 &&
        {1, 2}.contains(semester) &&
        RegExp(r'^20\d\d-\d\d-\d\d$').hasMatch(date) &&
        d != null &&
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}' ==
            date;
  }

  String get yearTerm => '$year-${year + 1}-$semester';
  String get termLabel => '$year–${year + 1} · 第 $semester 学期';
  Map<String, dynamic> toJson() => {
    'year': year,
    'semester': semester,
    'date': date,
  };
  factory RunningQuery.fromJson(Map<String, dynamic> r) {
    if (r['year'] is! int || r['semester'] is! int) {
      throw ApiException('考勤查询学期无法识别');
    }
    final q = RunningQuery(
      r['year'] as int,
      r['semester'] as int,
      _text(r, 'date'),
    );
    if (!q.valid) throw ApiException('考勤查询日期或学期不正确');
    return q;
  }
}

class DirectRunTerm {
  final String year, count;
  final int semester;
  const DirectRunTerm(this.year, this.semester, this.count);
  String get label => '${year.replaceFirst('-', '–')} · 第 $semester 学期';
  Map<String, dynamic> toJson() => {
    'year': year,
    'semester': semester,
    'count': count,
  };
  factory DirectRunTerm.fromJson(Map<String, dynamic> r) {
    final y = _text(r, 'year'), count = _text(r, 'count'), s = r['semester'];
    if (s is! int || !_validTerm(y, s) || count.isEmpty) {
      throw ApiException('官方学期次数表未加载完整');
    }
    return DirectRunTerm(y, s, count);
  }
}

class RunAttendance {
  final Map<String, String> fields;
  const RunAttendance(this.fields);
  String value(String k) => fields[k] ?? '';
  String validity(String kind, int? property) {
    if (kind == 'app') {
      return value('servresp') == 'success'
          ? '有效'
          : value('servresp').isEmpty
          ? '未提供'
          : value('servresp');
    }
    final mark = value('mark');
    if (!{'0', '1'}.contains(mark) || property == null) return '未提供';
    final ok = property == 1
        ? mark == '1'
        : mark == '1' || (mark == '0' && value('notmarkreason').isEmpty);
    final prefix = value('nomark').isNotEmpty && value('nomark') != '0'
        ? '强制'
        : '';
    return '$prefix${ok ? '有效' : '无效'}';
  }

  String get duration {
    final raw = value('costtime'), n = double.tryParse(raw);
    if (n == null || !n.isFinite || n < 0) return raw;
    final s = n.floor();
    return '${s ~/ 3600}时${s % 3600 ~/ 60}分${s % 60}秒';
  }

  Map<String, dynamic> toJson() => fields;
  factory RunAttendance.fromJson(Map<String, dynamic> r) => RunAttendance({
    for (final k in [
      'id',
      'eventname',
      'swaptime',
      'times',
      'location',
      'distrname',
      'costtime',
      'mark',
      'nomark',
      'notmarkreason',
      'dates',
      'distances',
      'runspeed',
      'servresp',
    ])
      k: _text(r, k),
  });
}

class RunningDay {
  final RunningQuery query;
  final int total;
  final String kind;
  final int? property;
  final List<RunAttendance> rows;
  const RunningDay(this.query, this.total, this.kind, this.property, this.rows);
  bool get truncated => rows.length < total;
  Map<String, dynamic> toJson() => {
    ...query.toJson(),
    'total': total,
    'kind': kind,
    'property': property,
    'rows': rows.map((r) => r.toJson()).toList(),
  };
  factory RunningDay.fromJson(Map<String, dynamic> r) {
    final q = RunningQuery.fromJson(r), raw = r['rows'], total = r['total'];
    if (total is! int ||
        total < 0 ||
        raw is! List ||
        raw.length > 200 ||
        raw.length > total ||
        raw.length < (total > 200 ? 200 : total)) {
      throw ApiException('考勤明细分页未读取完整，请重试');
    }
    final kind = _text(r, 'kind');
    if (kind.isEmpty) throw ApiException('考勤明细类型未返回');
    final property = int.tryParse(_text(r, 'property'));
    final rows = raw
        .map((e) => RunAttendance.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    for (final row in rows) {
      final time = row
          .value(kind == 'app' ? 'dates' : 'swaptime')
          .replaceAll('/', '-');
      final date = RegExp(r'^20\d\d-\d\d-\d\d').firstMatch(time)?.group(0);
      if (date != null && date != q.date) {
        throw ApiException('官方流水日期与查询条件不一致，请重新查询');
      }
    }
    final ids = rows
        .map((e) => e.value('id'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (ids.toSet().length != ids.length) {
      throw ApiException('考勤分页返回重复记录，请重新查询');
    }
    return RunningDay(q, total, kind, property, rows);
  }
}

class DirectRunningReport {
  final String studentId, name, className, college;
  final List<DirectRunTerm> terms;
  final RunningDay day;
  const DirectRunningReport(
    this.studentId,
    this.name,
    this.className,
    this.college,
    this.terms,
    this.day,
  );
  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'name': name,
    'className': className,
    'college': college,
    'terms': terms.map((t) => t.toJson()).toList(),
    'day': day.toJson(),
  };
  factory DirectRunningReport.parse(
    Map<String, dynamic> root,
    String user, {
    RunningQuery? expected,
  }) {
    if (root['error'] is String) throw ApiException(root['error'] as String);
    final id = _text(root, 'studentId'), raw = root['terms'];
    if (id.isEmpty || id != user) {
      throw ApiException('健康云账号与当前本机档案不一致，请使用同一学号登录');
    }
    if (raw is! List || raw.isEmpty || raw.length > 80 || root['day'] is! Map) {
      throw ApiException('官方跑步统计或考勤明细未完整返回');
    }
    final terms = raw
        .map((e) => DirectRunTerm.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    if (terms.map((e) => e.label).toSet().length != terms.length) {
      throw ApiException('平台返回重复学期，请重试');
    }
    terms.sort((a, b) {
      final y = b.year.compareTo(a.year);
      return y == 0 ? b.semester.compareTo(a.semester) : y;
    });
    final day = RunningDay.fromJson(
      Map<String, dynamic>.from(root['day'] as Map),
    );
    if (expected != null &&
        (day.query.year != expected.year ||
            day.query.semester != expected.semester ||
            day.query.date != expected.date)) {
      throw ApiException('考勤结果与所选日期或学期不一致，未覆盖缓存');
    }
    return DirectRunningReport(
      id,
      _text(root, 'name'),
      _text(root, 'className'),
      _text(root, 'college'),
      terms,
      day,
    );
  }
}

DirectRunningReport demoRunningReport(RunningQuery q) => DirectRunningReport(
  'demo',
  '演示同学',
  '演示班级',
  '演示学院',
  const [
    DirectRunTerm('2026-2027', 1, '42'),
    DirectRunTerm('2025-2026', 2, '60'),
  ],
  RunningDay(q, 1, 'attendance', 0, const [
    RunAttendance({
      'id': 'demo-1',
      'eventname': '环湖跑（示例）',
      'swaptime': '18:00:00（示例）',
      'times': '3',
      'location': 'A 点（示例）',
      'distrname': '示例区域',
      'costtime': '600',
      'mark': '1',
      'nomark': '0',
      'notmarkreason': '',
    }),
  ]),
);

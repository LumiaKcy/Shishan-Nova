import 'dart:convert';

class ApiException implements Exception {
  final String message;
  final bool expired;
  ApiException(this.message, {this.expired = false});

  @override
  String toString() => message;
}

class Term {
  final int year;
  final int semester;

  const Term(this.year, this.semester);

  String get label => '$year–${year + 1} · 第 $semester 学期';

  static Term current([DateTime? date]) {
    final now = date ?? DateTime.now();
    final year = now.month >= 8 ? now.year : now.year - 1;
    final semester = (now.month >= 2 && now.month <= 7) ? 2 : 1;
    return Term(year, semester);
  }

  /// The most recent term whose grades are normally out: while a term is still
  /// being taught (Aug–Dec, Feb–Jun) that is the previous term; in its exam
  /// month (Jan, Jul) grades start arriving for the current one.
  static Term latestGraded([DateTime? date]) {
    final now = date ?? DateTime.now();
    final current = Term.current(now);
    if (now.month == 1 || now.month == 7) return current;
    return current.semester == 2
        ? Term(current.year, 1)
        : Term(current.year - 1, 2);
  }

  Map<String, dynamic> toJson() => {'year': year, 'semester': semester};

  factory Term.fromJson(Map<String, dynamic> json) =>
      Term(json['year'] as int, json['semester'] as int);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Term &&
          runtimeType == other.runtimeType &&
          year == other.year &&
          semester == other.semester;

  @override
  int get hashCode => Object.hash(year, semester);
}

class Course {
  final String name;
  final String room;
  final String teacher;
  final int day; // 1-7
  final int start; // 1-24
  final int length; // 1-24
  final List<int> weeks;
  final String assessment;
  final String courseCode;
  final double? credit;
  final bool manual;

  const Course({
    required this.name,
    this.room = '',
    this.teacher = '',
    required this.day,
    required this.start,
    required this.length,
    this.weeks = const [],
    this.assessment = '',
    this.courseCode = '',
    this.credit,
    this.manual = false,
  });

  bool active(int week) => weeks.isEmpty || weeks.contains(week);

  String get periods => '第 $start–${start + length - 1} 节';

  /// 判断两门课在星期、节次和周次上是否存在重叠冲突。
  bool conflictsWith(Course other) {
    if (day != other.day) return false;
    final end = start + (length > 0 ? length : 1);
    final otherEnd = other.start + (other.length > 0 ? other.length : 1);
    if (start >= otherEnd || other.start >= end) return false;
    if (weeks.isEmpty || other.weeks.isEmpty) return true;
    return weeks.any(other.weeks.contains);
  }

  Course copyWith({
    String? name,
    String? room,
    String? teacher,
    int? day,
    int? start,
    int? length,
    List<int>? weeks,
    String? assessment,
    String? courseCode,
    double? credit,
    bool? manual,
  }) {
    return Course(
      name: name ?? this.name,
      room: room ?? this.room,
      teacher: teacher ?? this.teacher,
      day: day ?? this.day,
      start: start ?? this.start,
      length: length ?? this.length,
      weeks: weeks ?? this.weeks,
      assessment: assessment ?? this.assessment,
      courseCode: courseCode ?? this.courseCode,
      credit: credit ?? this.credit,
      manual: manual ?? this.manual,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'room': room,
    'teacher': teacher,
    'day': day,
    'start': start,
    'length': length,
    'weeks': weeks,
    'assessment': assessment,
    'courseCode': courseCode,
    'credit': credit,
    if (manual) 'manual': true,
  };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    name: json['name'] as String? ?? '',
    room: json['room'] as String? ?? '',
    teacher: json['teacher'] as String? ?? '',
    day: json['day'] as int? ?? 1,
    start: json['start'] as int? ?? 1,
    length: json['length'] as int? ?? 1,
    weeks:
        (json['weeks'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        const [],
    assessment: json['assessment'] as String? ?? '',
    courseCode: json['courseCode'] as String? ?? '',
    credit: (json['credit'] as num?)?.toDouble(),
    manual: json['manual'] as bool? ?? false,
  );

  static bool _sameWeeks(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Course &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          room == other.room &&
          teacher == other.teacher &&
          day == other.day &&
          start == other.start &&
          length == other.length &&
          _sameWeeks(weeks, other.weeks) &&
          assessment == other.assessment &&
          courseCode == other.courseCode &&
          credit == other.credit &&
          manual == other.manual;

  @override
  int get hashCode => Object.hash(
    name,
    room,
    teacher,
    day,
    start,
    length,
    Object.hashAll(weeks),
    assessment,
    courseCode,
    credit,
    manual,
  );
}

class UnscheduledCourse {
  final String name;
  final String teacher;
  final String room;
  final String assessment;
  final String courseCode;
  final String details;
  final double? credit;

  const UnscheduledCourse({
    required this.name,
    this.teacher = '',
    this.room = '',
    this.assessment = '',
    this.courseCode = '',
    this.details = '',
    this.credit,
  });

  UnscheduledCourse copyWith({String? assessment, double? credit}) =>
      UnscheduledCourse(
        name: name,
        teacher: teacher,
        room: room,
        assessment: assessment ?? this.assessment,
        courseCode: courseCode,
        details: details,
        credit: credit ?? this.credit,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'teacher': teacher,
    'room': room,
    'assessment': assessment,
    'courseCode': courseCode,
    'details': details,
    'credit': credit,
  };

  factory UnscheduledCourse.fromJson(Map<String, dynamic> json) =>
      UnscheduledCourse(
        name: json['name'] as String? ?? '',
        teacher: json['teacher'] as String? ?? '',
        room: json['room'] as String? ?? '',
        assessment: json['assessment'] as String? ?? '',
        courseCode: json['courseCode'] as String? ?? '',
        details: json['details'] as String? ?? '',
        credit: (json['credit'] as num?)?.toDouble(),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnscheduledCourse &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          teacher == other.teacher &&
          room == other.room &&
          assessment == other.assessment &&
          courseCode == other.courseCode &&
          details == other.details &&
          credit == other.credit;

  @override
  int get hashCode =>
      Object.hash(name, teacher, room, assessment, courseCode, details, credit);
}

class Score {
  final String name;
  final String value;
  final double? credit;
  final double? gpa;
  final String category;

  const Score({
    required this.name,
    required this.value,
    this.credit,
    this.gpa,
    this.category = '',
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'value': value,
    'credit': credit,
    'gpa': gpa,
    'category': category,
  };

  factory Score.fromJson(Map<String, dynamic> json) => Score(
    name: json['name'] as String? ?? '',
    value: json['value'] as String? ?? '',
    credit: (json['credit'] as num?)?.toDouble(),
    gpa: (json['gpa'] as num?)?.toDouble(),
    category: json['category'] as String? ?? '',
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Score &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          value == other.value &&
          credit == other.credit &&
          gpa == other.gpa &&
          category == other.category;

  @override
  int get hashCode => Object.hash(name, value, credit, gpa, category);
}

class CourseMetadata {
  final String name;
  final String teacher;
  final String assessment;
  final double? credit;
  final String courseCode;
  final bool unscheduled;
  final String details;

  const CourseMetadata({
    required this.name,
    this.teacher = '',
    this.assessment = '',
    this.credit,
    this.courseCode = '',
    this.unscheduled = false,
    this.details = '',
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'teacher': teacher,
    'assessment': assessment,
    'credit': credit,
    'courseCode': courseCode,
    'unscheduled': unscheduled,
    'details': details,
  };

  factory CourseMetadata.fromJson(Map<String, dynamic> json) => CourseMetadata(
    name: json['name'] as String? ?? '',
    teacher: json['teacher'] as String? ?? '',
    assessment: json['assessment'] as String? ?? '',
    credit: (json['credit'] as num?)?.toDouble(),
    courseCode: json['courseCode'] as String? ?? '',
    unscheduled: json['unscheduled'] as bool? ?? false,
    details: json['details'] as String? ?? '',
  );
}

class Snapshot {
  final Term term;
  final DateTime? startDate;
  final List<Course> courses;
  final List<Score> scores;
  final int tableAt;
  final int scoresAt;
  final Term? scoreTerm;
  final List<UnscheduledCourse> unscheduledCourses;
  final List<CourseMetadata> courseMetadata;
  final int metadataAt;
  final String tableSource;
  final String scoreSource;

  const Snapshot({
    required this.term,
    this.startDate,
    this.courses = const [],
    this.scores = const [],
    this.tableAt = 0,
    this.scoresAt = 0,
    this.scoreTerm,
    this.unscheduledCourses = const [],
    this.courseMetadata = const [],
    this.metadataAt = 0,
    this.tableSource = 'legacy',
    this.scoreSource = 'legacy',
  });

  Snapshot copyWith({
    Term? term,
    DateTime? startDate,
    bool clearStartDate = false,
    List<Course>? courses,
    List<Score>? scores,
    int? tableAt,
    int? scoresAt,
    Term? scoreTerm,
    List<UnscheduledCourse>? unscheduledCourses,
    List<CourseMetadata>? courseMetadata,
    int? metadataAt,
    String? tableSource,
    String? scoreSource,
  }) {
    return Snapshot(
      term: term ?? this.term,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      courses: courses ?? this.courses,
      scores: scores ?? this.scores,
      tableAt: tableAt ?? this.tableAt,
      scoresAt: scoresAt ?? this.scoresAt,
      scoreTerm: scoreTerm ?? this.scoreTerm,
      unscheduledCourses: unscheduledCourses ?? this.unscheduledCourses,
      courseMetadata: courseMetadata ?? this.courseMetadata,
      metadataAt: metadataAt ?? this.metadataAt,
      tableSource: tableSource ?? this.tableSource,
      scoreSource: scoreSource ?? this.scoreSource,
    );
  }

  Map<String, dynamic> toJson() => {
    'term': term.toJson(),
    'startDate': startDate?.toIso8601String(),
    'courses': courses.map((c) => c.toJson()).toList(),
    'scores': scores.map((s) => s.toJson()).toList(),
    'tableAt': tableAt,
    'scoresAt': scoresAt,
    'scoreTerm': scoreTerm?.toJson(),
    'unscheduledCourses': unscheduledCourses.map((u) => u.toJson()).toList(),
    'courseMetadata': courseMetadata.map((m) => m.toJson()).toList(),
    'metadataAt': metadataAt,
    'tableSource': tableSource,
    'scoreSource': scoreSource,
  };

  factory Snapshot.fromJson(Map<String, dynamic> json) => Snapshot(
    term: Term.fromJson(json['term'] as Map<String, dynamic>),
    startDate: json['startDate'] != null
        ? DateTime.tryParse(json['startDate'] as String)
        : null,
    courses:
        (json['courses'] as List<dynamic>?)
            ?.map((c) => Course.fromJson(c as Map<String, dynamic>))
            .toList() ??
        const [],
    scores:
        (json['scores'] as List<dynamic>?)
            ?.map((s) => Score.fromJson(s as Map<String, dynamic>))
            .toList() ??
        const [],
    tableAt: json['tableAt'] as int? ?? 0,
    scoresAt: json['scoresAt'] as int? ?? 0,
    scoreTerm: json['scoreTerm'] != null
        ? Term.fromJson(json['scoreTerm'] as Map<String, dynamic>)
        : null,
    unscheduledCourses:
        (json['unscheduledCourses'] as List<dynamic>?)
            ?.map((u) => UnscheduledCourse.fromJson(u as Map<String, dynamic>))
            .toList() ??
        const [],
    courseMetadata:
        (json['courseMetadata'] as List<dynamic>?)
            ?.map((m) => CourseMetadata.fromJson(m as Map<String, dynamic>))
            .toList() ??
        const [],
    metadataAt: json['metadataAt'] as int? ?? 0,
    tableSource: json['tableSource'] as String? ?? 'legacy',
    scoreSource: json['scoreSource'] as String? ?? 'legacy',
  );
}

int? currentWeek(DateTime? start, [DateTime? date]) {
  if (start == null) return null;
  final now = date ?? DateTime.now();
  final startDateOnly = DateTime.utc(start.year, start.month, start.day);
  final nowDateOnly = DateTime.utc(now.year, now.month, now.day);
  final days = nowDateOnly.difference(startDateOnly).inDays;
  if (days < 0) return null;
  final week = (days ~/ 7) + 1;
  return (week >= 1 && week <= 30) ? week : null;
}

List<int> parseWeeks(String text) {
  final clean = text.replaceAll('周', '');
  final parts = clean.split(RegExp('[,，、;]'));
  final result = <int>{};

  for (final part in parts) {
    final matches = RegExp(r'\d+')
        .allMatches(part)
        .map((m) => int.parse(m.group(0)!))
        .toList();
    if (matches.length >= 2 && RegExp(r'[-~至—]').hasMatch(part)) {
      final start = matches[0];
      final end = matches[1] > 60 ? 60 : matches[1];
      for (var i = start; i <= end; i++) {
        if (part.contains('单') && i % 2 == 0) continue;
        if (part.contains('双') && i % 2 != 0) continue;
        if (i >= 1 && i <= 60) result.add(i);
      }
    } else if (matches.length == 1) {
      if (matches[0] >= 1 && matches[0] <= 60) result.add(matches[0]);
    }
  }

  final sorted = result.toList()..sort();
  return sorted;
}

double? weightedGpa(List<Score> scores) {
  final eligible = scores.where(
    (s) =>
        s.credit != null &&
        s.credit!.isFinite &&
        s.credit! > 0 &&
        s.gpa != null &&
        s.gpa!.isFinite &&
        s.gpa! >= 0,
  );
  final totalCredits = eligible.fold<double>(0.0, (acc, s) => acc + s.credit!);
  if (totalCredits <= 0) return null;
  final totalPoints = eligible.fold<double>(
    0.0,
    (acc, s) => acc + s.credit! * s.gpa!,
  );
  return totalPoints / totalCredits;
}

String normalizedCourseName(String name) {
  var s = name;
  for (final symbol in ['◇', '☆', '○', '□', '△']) {
    if (s.contains(symbol)) {
      s = s.substring(0, s.indexOf(symbol));
    }
  }
  return s
      .replaceAll('（', '(')
      .replaceAll('）', ')')
      .replaceAll(RegExp(r'\s+'), '')
      .trim();
}

class Protocol {
  static String _string(Map<String, dynamic> map, String key) {
    final v = map[key];
    return v == null ? '' : v.toString().trim();
  }

  static String _first(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final s = _string(map, k);
      if (s.isNotEmpty) return s;
    }
    return '';
  }

  static String _assessment(Map<String, dynamic> map) =>
      _first(map, ['assessment', 'assessmentMethod', 'khfsmc', 'khxs', '考核形式']);

  static double? _credit(Map<String, dynamic> map) {
    final s = _first(map, ['credit', 'xf', '学分']);
    final v = double.tryParse(s);
    return (v != null && v.isFinite && v >= 0) ? v : null;
  }

  static bool _noFixedTime(Map<String, dynamic> map) {
    final day = (map['day'] as num?)?.toInt() ?? 0;
    final start = (map['start'] as num?)?.toInt() ?? 0;
    final step = (map['step'] as num?)?.toInt() ?? 0;
    return day == 0 && start == 0 && step == 0;
  }

  static Map<String, dynamic> dataObject(dynamic root) {
    if (root is! Map<String, dynamic>) throw ApiException('服务器未返回数据对象');
    final val = root['data'];
    if (val is Map<String, dynamic>) return val;
    if (val is String) {
      try {
        final parsed = jsonDecode(val);
        if (parsed is Map<String, dynamic>) return parsed;
      } catch (_) {}
      throw ApiException('服务器数据格式不符合预期');
    }
    throw ApiException('服务器未返回数据对象');
  }

  static List<dynamic> dataArray(dynamic root) {
    if (root is! Map<String, dynamic>) throw ApiException('服务器列表格式不符合预期');
    final val = root['data'];
    if (val is List<dynamic>) return val;
    if (val is Map<String, dynamic>) {
      final list = val['data'];
      if (list is List<dynamic>) return list;
    }
    throw ApiException('服务器未返回列表');
  }

  static List<Course> courses(Map<String, dynamic> data) {
    final rows = data['timetableModels'];
    if (rows is! List<dynamic>) {
      throw ApiException('课表缺少 timetableModels 字段，需适配接口');
    }

    final list = <Course>[];
    for (final item in rows) {
      if (item is! Map<String, dynamic>) continue;
      if (_noFixedTime(item)) continue;

      List<int> weeks = [];
      final weekList = item['weekList'];
      if (weekList is List<dynamic>) {
        weeks = weekList
            .map((e) => int.tryParse(e.toString()) ?? 0)
            .where((w) => w > 0)
            .toList();
      }
      if (weeks.isEmpty) {
        weeks = parseWeeks(_string(item, 'weeks'));
      }

      final day = (item['day'] as num?)?.toInt() ?? 0;
      final start = (item['start'] as num?)?.toInt() ?? 0;
      final step = (item['step'] as num?)?.toInt() ?? 0;
      final name = _string(item, 'name');

      if (day < 1 ||
          day > 7 ||
          start < 1 ||
          start > 24 ||
          step < 1 ||
          step > 24 ||
          name.isEmpty) {
        throw ApiException('课表含有无法识别的课程时段');
      }

      list.add(
        Course(
          name: name,
          room: _string(item, 'room'),
          teacher: _string(item, 'teacher'),
          day: day,
          start: start,
          length: step,
          weeks: weeks,
          assessment: _assessment(item),
          courseCode: _first(item, ['courseCode', 'kch']),
          credit: _credit(item),
        ),
      );
    }
    return list;
  }

  static List<UnscheduledCourse> unscheduledCourses(Map<String, dynamic> data) {
    UnscheduledCourse parse(Map<String, dynamic> row) {
      final name = _first(row, ['name', 'kcmc']);
      if (name.isEmpty) throw ApiException('无固定时间课程缺少名称，请核对接口数据');
      final detailsList = [
        _first(row, ['time']),
        _first(row, ['remark', 'bz']),
      ].where((s) => s.isNotEmpty).toSet().join('\n');

      return UnscheduledCourse(
        name: name,
        teacher: _first(row, ['teacher', 'jsmc']),
        room: _first(row, ['room', 'cdmc']),
        assessment: _assessment(row),
        courseCode: _first(row, ['courseCode', 'kch']),
        details: detailsList,
        credit: _credit(row),
      );
    }

    final result = <UnscheduledCourse>[];
    final raw = data['others'];
    if (raw != null && raw is! List<dynamic>) {
      throw ApiException('无固定时间课程列表格式不符合预期');
    }
    if (raw is List<dynamic>) {
      for (final row in raw) {
        if (row is String && row.trim().isNotEmpty) {
          final trimmed = row.trim();
          var name = trimmed;
          for (final symbol in ['◇', '☆', '○', '□', '△']) {
            if (name.contains(symbol)) {
              name = name.substring(0, name.indexOf(symbol)).trim();
            }
          }
          result.add(
            UnscheduledCourse(
              name: name.isEmpty ? trimmed : name,
              details: name != trimmed ? trimmed : '',
            ),
          );
        } else if (row is Map<String, dynamic>) {
          result.add(parse(row));
        } else {
          throw ApiException('无固定时间课程内容格式不符合预期');
        }
      }
    }

    final timetableModels = data['timetableModels'];
    if (timetableModels is List<dynamic>) {
      for (final row in timetableModels) {
        if (row is Map<String, dynamic> && _noFixedTime(row)) {
          result.add(parse(row));
        }
      }
    }

    return result.toSet().toList();
  }

  static List<Score> scores(List<dynamic> rows) {
    final list = <Score>[];
    for (final item in rows) {
      if (item is! Map<String, dynamic>) continue;
      final kcmc = _string(item, 'kcmc');
      if (kcmc.isEmpty) throw ApiException('成绩缺少课程名称，需适配接口');
      final cj = _string(item, 'cj');
      final xf = double.tryParse(_string(item, 'xf'));
      final jd = double.tryParse(_string(item, 'jd'));
      final kcxzmc = _string(item, 'kcxzmc');

      list.add(
        Score(
          name: kcmc,
          value: cj.isEmpty ? '待公布' : cj,
          credit: (xf != null && xf.isFinite && xf >= 0) ? xf : null,
          gpa: (jd != null && jd.isFinite && jd >= 0) ? jd : null,
          category: kcxzmc,
        ),
      );
    }
    return list;
  }
}

class Demo {
  static Snapshot snapshot() {
    final today = DateTime.now();
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final startDate = monday.subtract(const Duration(days: 9 * 7)); // 第 10 周
    final allWeeks = List<int>.generate(18, (i) => i + 1);

    return Snapshot(
      term: Term.current(),
      startDate: startDate,
      courses: [
        Course(
          name: '植物学',
          room: '三教 · B203',
          teacher: '林老师',
          day: 1,
          start: 1,
          length: 2,
          weeks: allWeeks,
          assessment: '考试',
          courseCode: 'DEMO-001',
          credit: 3.5,
        ),
        Course(
          name: '高等数学 A',
          room: '一教 · A102',
          teacher: '张老师',
          day: today.weekday,
          start: 3,
          length: 2,
          weeks: allWeeks,
        ),
        Course(
          name: '大学英语',
          room: '人文楼 · 305',
          teacher: '陈老师',
          day: today.weekday,
          start: 7,
          length: 2,
          weeks: allWeeks,
        ),
        Course(
          name: '程序设计基础',
          room: '信息楼 · 402',
          teacher: '王老师',
          day: 3,
          start: 5,
          length: 2,
          weeks: allWeeks,
        ),
        Course(
          name: '大学体育',
          room: '东运动场',
          teacher: '刘老师',
          day: 5,
          start: 9,
          length: 2,
          weeks: allWeeks,
        ),
      ],
      scores: const [
        Score(
          name: '高等数学 A',
          value: '92',
          credit: 5.0,
          gpa: 4.2,
          category: '必修',
        ),
        Score(name: '大学英语', value: '88', credit: 3.0, gpa: 3.8, category: '必修'),
        Score(name: '植物学', value: '95', credit: 3.5, gpa: 4.5, category: '必修'),
        Score(
          name: '程序设计基础',
          value: '91',
          credit: 3.0,
          gpa: 4.1,
          category: '选修',
        ),
      ],
      tableAt: DateTime.now().millisecondsSinceEpoch,
      scoresAt: DateTime.now().millisecondsSinceEpoch,
      scoreTerm: Term.current(),
      unscheduledCourses: const [
        UnscheduledCourse(
          name: '社会实践',
          teacher: '陈老师',
          assessment: '考查',
          details: '示例：具体安排由教学单位另行通知',
          credit: 2.0,
        ),
        UnscheduledCourse(name: '形势与政策'),
      ],
    );
  }
}

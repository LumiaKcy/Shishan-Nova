import 'models.dart';

class SportsComponent {
  final String name,
      result,
      score,
      makeupResult,
      makeupScore,
      converted,
      recordedAt;
  const SportsComponent({
    required this.name,
    this.result = '',
    this.score = '',
    this.makeupResult = '',
    this.makeupScore = '',
    this.converted = '',
    this.recordedAt = '',
  });
  factory SportsComponent.fromJson(Map<String, dynamic> r) => SportsComponent(
    name: field(r, 'name'),
    result: field(r, 'result'),
    score: field(r, 'score'),
    makeupResult: field(r, 'makeupResult'),
    makeupScore: field(r, 'makeupScore'),
    converted: field(r, 'converted'),
    recordedAt: field(r, 'recordedAt'),
  );
  Map<String, dynamic> toJson() => {
    'name': name,
    'result': result,
    'score': score,
    'makeupResult': makeupResult,
    'makeupScore': makeupScore,
    'converted': converted,
    'recordedAt': recordedAt,
  };
}

String field(Map<String, dynamic> r, String key) {
  final v = r[key];
  if (v != null && v is! String) throw ApiException('体育成绩字段格式变化，请打开官方页面核对');
  return (v as String? ?? '').trim();
}

class SportsCourseScore {
  final String year,
      course,
      actualScore,
      actualGrade,
      termScore,
      termGrade,
      special,
      teacher;
  final int semester;
  final List<SportsComponent> items;
  const SportsCourseScore({
    required this.year,
    required this.semester,
    required this.course,
    this.actualScore = '',
    this.actualGrade = '',
    this.termScore = '',
    this.termGrade = '',
    this.special = '',
    this.teacher = '',
    this.items = const [],
  });
  String get termLabel => '$year · 第 $semester 学期';
  bool get onlyFitness =>
      items.isNotEmpty &&
      items.every(
        (i) =>
            RegExp(r'体测|体质|^(立定跳远|引体|仰卧|50米|800|1000|肺活量|坐位体前屈|身高|体重|BMI)')
                .hasMatch(i.name),
      );
  factory SportsCourseScore.fromJson(Map<String, dynamic> r) {
    final year = field(r, 'year'), course = field(r, 'course');
    final years = year.split('-').map(int.tryParse).toList();
    if (!RegExp(r'^20\d\d-20\d\d$').hasMatch(year) ||
        years.length != 2 ||
        years[1] != years[0]! + 1 ||
        r['semester'] is! int ||
        !{1, 2}.contains(r['semester']) ||
        course.isEmpty) {
      throw ApiException('体育课程学年或学期无法识别，请核对官方页面');
    }
    final raw = r['items'];
    if (raw is! List || raw.isEmpty || raw.length > 60) {
      throw ApiException('体育成绩明细未加载完整，请展开成绩后重试');
    }
    final items = raw
        .map(
          (e) => SportsComponent.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    if (items.any((i) => i.name.isEmpty)) throw ApiException('体育成绩缺少项目名称');
    return SportsCourseScore(
      year: year,
      semester: r['semester'] as int,
      course: course,
      actualScore: field(r, 'actualScore'),
      actualGrade: field(r, 'actualGrade'),
      termScore: field(r, 'termScore'),
      termGrade: field(r, 'termGrade'),
      special: field(r, 'special'),
      teacher: field(r, 'teacher'),
      items: items,
    );
  }
  Map<String, dynamic> toJson() => {
    'year': year,
    'semester': semester,
    'course': course,
    'actualScore': actualScore,
    'actualGrade': actualGrade,
    'termScore': termScore,
    'termGrade': termGrade,
    'special': special,
    'teacher': teacher,
    'items': items.map((i) => i.toJson()).toList(),
  };
}

class SportsReport {
  final String studentId;
  final List<SportsCourseScore> courses;
  const SportsReport(this.studentId, this.courses);
  factory SportsReport.parse(Map<String, dynamic> root, String expectedUser) {
    if (root['error'] is String) throw ApiException(root['error'] as String);
    final studentId = field(root, 'studentId');
    if (studentId.isEmpty || studentId != expectedUser) {
      throw ApiException('健康云账号与当前应用账号不一致，请使用同一学号登录');
    }
    final raw = root['courses'];
    if (raw is! List || raw.isEmpty || raw.length > 80) {
      throw ApiException('平台未返回可读取的体育课程成绩，请进入体育成绩页后重试');
    }
    final unique = <String, SportsCourseScore>{};
    for (final value in raw) {
      if (value is! Map) throw ApiException('体育成绩列表格式发生变化');
      final course = SportsCourseScore.fromJson(
        Map<String, dynamic>.from(value),
      );
      final key =
          '${course.year}:${course.semester}:${course.course}:${course.teacher}';
      if (unique.containsKey(key)) throw ApiException('平台返回重复课程，请刷新页面后重试');
      unique[key] = course;
    }
    final courses = unique.values.toList()
      ..sort((a, b) {
        final y = b.year.compareTo(a.year);
        return y != 0 ? y : b.semester.compareTo(a.semester);
      });
    return SportsReport(studentId, courses);
  }
  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'courses': courses.map((c) => c.toJson()).toList(),
  };
}

const demoSportsReport = SportsReport('demo', [
  SportsCourseScore(
    year: '2026-2027',
    semester: 1,
    course: '羽毛球（示例）',
    termScore: '10',
    actualScore: '10',
    termGrade: '不及格',
    items: [
      SportsComponent(
        name: '50米(导入)',
        result: '8.0',
        score: '75.0',
        converted: '3.8',
      ),
      SportsComponent(
        name: '立定跳远(导入)',
        result: '200',
        score: '60.0',
        converted: '6.2',
      ),
    ],
  ),
  SportsCourseScore(
    year: '2025-2026',
    semester: 2,
    course: '游泳（示例）',
    termScore: '85',
    termGrade: '良',
    items: [
      SportsComponent(
        name: '游泳专项',
        result: '90',
        score: '90.0',
        converted: '49.5',
      ),
      SportsComponent(
        name: '在线理论',
        result: '80',
        score: '80.0',
        converted: '4.0',
      ),
    ],
  ),
]);

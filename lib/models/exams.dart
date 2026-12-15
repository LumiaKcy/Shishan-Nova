import 'models.dart';

class ExamScope {
  final int year;
  final int semester;
  const ExamScope(this.year, this.semester);
  factory ExamScope.current() {
    final t = Term.current();
    return ExamScope(t.year, t.semester);
  }
  String get label =>
      '${year == 0 ? '全部学年' : '$year–${year + 1}'} · ${semester == 0 ? '全部学期' : '第 $semester 学期'}';
  Map<String, dynamic> toJson() => {'year': year, 'semester': semester};
  factory ExamScope.fromJson(Map<String, dynamic> row) {
    final y = row['year'];
    final s = row['semester'];
    if (y is! int ||
        (y != 0 && (y < 2000 || y > 2100)) ||
        s is! int ||
        s < 0 ||
        s > 2) {
      throw ApiException('考试学期格式不正确');
    }
    return ExamScope(y, s);
  }
  @override
  bool operator ==(Object other) =>
      other is ExamScope && year == other.year && semester == other.semester;
  @override
  int get hashCode => Object.hash(year, semester);
}

class Exam {
  final String course,
      name,
      time,
      room,
      seat,
      studentName,
      studentId,
      className;
  const Exam({
    required this.course,
    this.name = '',
    this.time = '',
    this.room = '',
    this.seat = '',
    this.studentName = '',
    this.studentId = '',
    this.className = '',
  });
  factory Exam.fromJson(Map<String, dynamic> row) {
    String field(String key) =>
        row[key] == null ? '' : row[key].toString().trim();
    final course = field('kcmc');
    if (course.isEmpty) throw ApiException('考试记录缺少课程名称，请稍后重试');
    return Exam(
      course: course,
      name: field('ksmc'),
      time: field('kssj'),
      room: field('cdmc'),
      seat: field('zwh'),
      studentName: field('xm'),
      studentId: field('xh'),
      className: field('bj'),
    );
  }
  Map<String, dynamic> toJson() => {
    'kcmc': course,
    'ksmc': name,
    'kssj': time,
    'cdmc': room,
    'zwh': seat,
    'xm': studentName,
    'xh': studentId,
    'bj': className,
  };
  // Use only an explicit calendar date followed by a clock time. Unknown formats
  // remain visible verbatim; they are never assigned an invented date.
  DateTime? get start {
    final m = RegExp(
      r'^(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})日?\s*(?:[（(][^0-9）)]*[）)]\s*)?[（(]?\s*(\d{1,2}):(\d{2})(?!\d)',
    ).firstMatch(time);
    if (m == null) return null;
    final n = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
    final date = DateTime(n[0], n[1], n[2], n[3], n[4]);
    if (date.year != n[0] ||
        date.month != n[1] ||
        date.day != n[2] ||
        n[3] > 23 ||
        n[4] > 59) {
      return null;
    }
    return date;
  }

  /// End clock time on the same day, e.g. `2026-11-16(09:00-11:00)`.
  /// Null when the source gives no explicit end; never estimated.
  DateTime? get end {
    final s = start;
    if (s == null) return null;
    final m = RegExp(r'\d{1,2}:\d{2}\s*[-–—~至到]\s*(\d{1,2}):(\d{2})(?!\d)')
        .firstMatch(time);
    if (m == null) return null;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    if (h > 23 || min > 59) return null;
    final e = DateTime(s.year, s.month, s.day, h, min);
    return e.isAfter(s) ? e : null;
  }

  /// Started but not yet ended. Requires an explicit end time.
  bool inProgress(DateTime now) {
    final s = start, e = end;
    return s != null && e != null && !now.isBefore(s) && now.isBefore(e);
  }

  /// Finished: past the explicit end, or past the start when no end is given.
  bool finished(DateTime now) {
    final s = start;
    if (s == null) return false;
    return !now.isBefore(end ?? s) && !inProgress(now);
  }

  /// Short student-facing status: 进行中 / 今天 19:00 / 明天 / 3 天后 / 已结束.
  /// Null when the time cannot be parsed.
  String? countdown(DateTime now) {
    final s = start;
    if (s == null) return null;
    if (inProgress(now)) return '进行中';
    if (finished(now)) return '已结束';
    final days = DateTime(
      s.year,
      s.month,
      s.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    String hm(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (days == 0) return '今天 ${hm(s)}';
    if (days == 1) return '明天 ${hm(s)}';
    if (days == 2) return '后天 ${hm(s)}';
    return '$days 天后';
  }
}

class ExamResult {
  final ExamScope scope;
  final List<Exam> exams;
  final int fetchedAt;
  final String source;
  const ExamResult(
    this.scope,
    this.exams,
    this.fetchedAt, {
    this.source = 'legacy',
  });
  factory ExamResult.fromResponse(
    ExamScope scope,
    Map<String, dynamic> response,
    int now, {
    String source = 'legacy',
  }) {
    final rows = Protocol.dataArray(response);
    final exams = rows.map((row) {
      if (row is! Map<String, dynamic>) throw ApiException('考试记录格式不符合预期');
      return Exam.fromJson(row);
    }).toList();
    // Stable chronological ordering, unknown times keep their server order.
    final indexed = exams.indexed.toList()
      ..sort((a, b) {
        final x = a.$2.start;
        final y = b.$2.start;
        if (x == null && y == null) return a.$1.compareTo(b.$1);
        if (x == null) return 1;
        if (y == null) return -1;
        final cmp = x.compareTo(y);
        return cmp == 0 ? a.$1.compareTo(b.$1) : cmp;
      });
    return ExamResult(
      scope,
      List.unmodifiable(indexed.map((r) => r.$2)),
      now,
      source: source,
    );
  }
  Map<String, dynamic> toJson() => {
    'scope': scope.toJson(),
    'exams': exams.map((e) => e.toJson()).toList(),
    'fetchedAt': fetchedAt,
    'source': source,
  };
  factory ExamResult.fromJson(Map<String, dynamic> row) =>
      ExamResult.fromResponse(
        ExamScope.fromJson(Map<String, dynamic>.from(row['scope'])),
        {'data': row['exams']},
        row['fetchedAt'] as int,
        source: row['source'] as String? ?? 'legacy',
      );
  Exam? next(DateTime now) {
    final current = Term.current(now);
    if (scope.year != 0 && scope.year != current.year) return null;
    if (scope.semester != 0 && scope.semester != current.semester) return null;
    return exams
        .where(
          (e) =>
              e.start != null && (!e.start!.isBefore(now) || e.inProgress(now)),
        )
        .firstOrNull;
  }

  /// Exams not finished yet, including ones whose time is still unpublished.
  int remaining(DateTime now) => exams.where((e) => !e.finished(now)).length;
}

ExamResult demoExams(ExamScope scope) {
  final date = DateTime.now().add(const Duration(days: 3));
  final day =
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  return ExamResult(scope, [
    Exam(
      course: '植物学（示例）',
      name: '期末考试',
      time: '$day 09:00-11:00',
      room: '第三教学楼 B203（示例）',
      seat: '18',
      className: '演示班级',
    ),
    const Exam(course: '大学英语（示例）', name: '口语考核', time: '具体时间另行通知'),
  ], DateTime.now().millisecondsSinceEpoch);
}

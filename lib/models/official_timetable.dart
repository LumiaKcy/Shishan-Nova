import 'models.dart';

/// App-normalized payload. Platform-specific readers must verify their own
/// response and map it into this shape; this is not a guessed remote schema.
class OfficialTimetable {
  final String studentId;
  final Term term;
  final List<Course> courses;
  final List<UnscheduledCourse> unscheduled;
  const OfficialTimetable(
    this.studentId,
    this.term,
    this.courses,
    this.unscheduled,
  );

  factory OfficialTimetable.parse(
    Map<String, dynamic> root,
    Term expected,
    String? account,
  ) {
    if (root['error'] != null) throw ApiException('${root['error']}');
    final id = root['studentId'];
    if (id is! String ||
        !RegExp(r'^\d{5,20}$').hasMatch(id) ||
        (account != null && account != id)) {
      throw ApiException('官方教务账号与本机档案不一致，未覆盖课表');
    }
    if (root['year'] != expected.year ||
        root['semester'] != expected.semester ||
        expected.year < 2000 ||
        expected.year > 2100 ||
        !{1, 2}.contains(expected.semester)) {
      throw ApiException('官方课表与所选学期不一致，未覆盖课表');
    }
    final raw = root['courses'], other = root['unscheduled'];
    if (root['complete'] != true ||
        raw is! List ||
        other is! List ||
        raw.length > 2000 ||
        other.length > 500) {
      throw ApiException('官方课表未完整返回，未覆盖课表');
    }
    if (raw.isEmpty && other.isEmpty && root['emptyConfirmed'] != true) {
      throw ApiException('官方返回空课表，需确认后才能覆盖现有数据');
    }
    final courses = <Course>[];
    for (final row in raw) {
      if (row is! Map<String, dynamic>) throw ApiException('课程格式变化，未覆盖课表');
      if (row['day'] is! int ||
          row['start'] is! int ||
          row['length'] is! int ||
          row['weeks'] is! List ||
          !(row['weeks'] as List).every((w) => w is int)) {
        throw ApiException('课程时间或周次缺失，未覆盖课表');
      }
      final c = Course.fromJson(row);
      if (c.name.trim().isEmpty ||
          c.day < 1 ||
          c.day > 7 ||
          c.start < 1 ||
          c.length < 1 ||
          c.start + c.length - 1 > 24 ||
          c.weeks.isEmpty ||
          c.weeks.any((w) => w < 1 || w > 60) ||
          (c.credit != null && (!c.credit!.isFinite || c.credit! < 0))) {
        throw ApiException('课程名称、时间或周次不完整，未覆盖课表');
      }
      final normalized = c.copyWith(
        manual: false,
        weeks: c.weeks.toSet().toList()..sort(),
      );
      if (!courses.contains(normalized)) courses.add(normalized);
    }
    final unscheduled = <UnscheduledCourse>[];
    for (final row in other) {
      if (row is! Map<String, dynamic>) throw ApiException('无固定时间课程格式变化');
      final c = UnscheduledCourse.fromJson(row);
      if (c.name.trim().isEmpty ||
          (c.credit != null && (!c.credit!.isFinite || c.credit! < 0))) {
        throw ApiException('无固定时间课程信息不完整');
      }
      unscheduled.add(c);
    }
    return OfficialTimetable(
      id,
      expected,
      List.unmodifiable(courses),
      List.unmodifiable(unscheduled),
    );
  }

  Snapshot merge(
    Snapshot? previous, {
    required bool overwriteManual,
    DateTime? savedStart,
    required int now,
  }) {
    final old = previous ?? Snapshot(term: term, startDate: savedStart);
    final same = old.term == term;
    return old.copyWith(
      term: term,
      startDate: same ? old.startDate ?? savedStart : null,
      clearStartDate: !same,
      courses: [
        ...courses,
        if (same && !overwriteManual) ...old.courses.where((c) => c.manual),
      ],
      unscheduledCourses: unscheduled,
      courseMetadata: const [],
      metadataAt: 0,
      tableAt: now,
      tableSource: 'official',
    );
  }
}
